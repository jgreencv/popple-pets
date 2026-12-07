class_name FroggleTutorial
extends Node
## v0.6 story: the first Popple. A Froggle waits by the Suiren docks; its Light Contract is the tutorial
## (words in act1.json "tutorial"; step rules in StoryAct1.tutorial_step). StoryDirector adds this after the
## wake-up when act1_woke is set and act1_froggle is not.
## It uses the NORMAL contract flow: the world's Space / ACT near a downed Popple opens ContractPanel (the systems
## lane adds the timed window there). This node only spawns the Froggle, shows the step card, and listens to
## world.contract.finished. It cannot be lost for good: if the Froggle slips away it comes back; a failed offer
## refunds its Essence and the Froggle trusts you a little more. Optional hooks, used when they exist:
## WildPopple.tutorial (does not flee or lunge), ContractPanel.is_open().

signal completed

const NEAR := 70.0

var world: Node
var hero: Node2D
var director: StoryDirector
var froggle: WildPopple
var at := Vector2.ZERO
var step := ""
var _ui: CanvasLayer
var _card: PanelContainer
var _title: Label
var _text: Label
var _dots: Control
var _done := false


func setup(w: Node, h: Node2D, d: StoryDirector, pos: Vector2) -> void:
	world = w
	hero = h
	director = d
	at = pos


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = CanvasLayer.new()
	_ui.layer = 11
	add_child(_ui)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD, 0.92))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.theme = UITheme.get_theme()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_card.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	_title = UITheme.label("LIGHT CONTRACT", UITheme.GOLD, 1, true)
	top.add_child(_title)
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(44, 9)
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.draw.connect(_draw_dots)
	top.add_child(_dots)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_ui.add_child(_card)
	StoryDirector.ignore_mouse(_card)
	_card.visible = false
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _refresh(true))
	if world and world.get("contract") != null:
		(world.get("contract") as Object).connect(&"finished", _on_contract)
	# your friends told you about Froggles: start with what they said (the contract chance reads Knowledge)
	var k: Contract.Knowledge = Game.knowledge
	k.value[StoryAct1.TUTORIAL_SPECIES] = maxi(k.get_k(StoryAct1.TUTORIAL_SPECIES), int(Contract.KNOWLEDGE["cap"]))
	_spawn()
	_layout()


func _spawn() -> void:
	if _done:
		return
	froggle = WildPopple.new()
	froggle.species_id = StringName(String(StoryAct1.tutorial().get("species", StoryAct1.TUTORIAL_SPECIES)))
	froggle.level = int(StoryAct1.tutorial().get("level", 2))
	froggle.wander_radius = 10.0
	if "tutorial" in froggle:
		froggle.set("tutorial", true)
	froggle.position = at
	froggle.set_meta(&"home", at)
	froggle.set_meta(&"story_tutorial", true)
	froggle.slipped_away.connect(func(_w: WildPopple) -> void:
		# it hops back onto its lily pad a moment later: the tutorial cannot be lost
		get_tree().create_timer(1.2).timeout.connect(_spawn))
	var actors: Node = world.get_node("Actors") if world.has_node("Actors") else world
	actors.add_child(froggle)
	print("[popple] tutorial froggle at %s" % at)


func show_card() -> void:
	_card.visible = true
	_refresh(true)


func panel_open() -> bool:
	var c: Object = world.get("contract") if world else null
	if c == null:
		return false
	if c.has_method(&"is_open") and bool(c.call(&"is_open")):
		return true
	# v0.6 systems: the offer is one step now (offer_now), so "confirm" = the contract circle is being drawn
	return bool(c.get("_open")) or bool(c.get("_busy"))


func _process(_delta: float) -> void:
	if _done or hero == null:
		return
	_card.visible = director != null and director.mode() == "" and not get_tree().paused or panel_open()
	_refresh(false)


func current_step() -> String:
	var f := froggle if is_instance_valid(froggle) and not froggle.defeated else null
	var near := f != null and hero.global_position.distance_to(f.global_position) <= NEAR
	return StoryAct1.tutorial_step(Game.flags.has(StoryAct1.FROGGLE_FLAG), near, f != null and f.downed, panel_open())


func _refresh(force: bool) -> void:
	var s := current_step()
	if s == step and not force:
		return
	step = s
	_text.text = StoryAct1.tutorial_prompt(step, Game.wants_touch())
	_dots.queue_redraw()
	_layout()
	_layout.call_deferred()


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	var w := minf(300.0, vs.x - 16.0)
	_card.custom_minimum_size = Vector2(w, 0)
	_text.custom_minimum_size = Vector2(w - 12, 0)
	_card.size = Vector2(w, 0)
	_card.reset_size()
	var y := safe.position.y + (72.0 if port else 76.0)
	if step == "confirm":  # the contract panel fills the top: sit right under it
		var c: Object = world.get("contract") if world else null
		var pn: Control = c.get("_panel") as Control if c != null and c.get("_panel") is Control else null
		y = (pn.position.y + pn.size.y + 6.0) if pn != null and pn.visible else y  # v0.6 nav: offer_now never shows the readout; its stale spot put this card on the toast line
	_card.position = Vector2(roundf((vs.x - w) / 2.0), roundf(y))


func _draw_dots() -> void:
	var n := 4
	var i := StoryAct1.tutorial_step_index(step)
	for k in n:
		var p := Vector2(_dots.size.x - (n - k) * 10.0, 1)
		_dots.draw_rect(Rect2(p, Vector2(7, 7)), UITheme.GOLD if k < i else Color(UITheme.EDGE, 0.9))
		if k == i:
			_dots.draw_rect(Rect2(p, Vector2(7, 7)), UITheme.LANTERN)


func _on_contract(w: WildPopple, ok: bool, attempted: bool) -> void:
	if _done or w != froggle or not attempted:
		return
	if not ok:
		# a tutorial never punishes: give the Essence back, and the Froggle trusts you a little more
		Game.add_essence(Contract.ESSENCE["fail_cost"])
		Events.toast.emit("The Froggle hops closer. Try again.")
		return
	_done = true
	_card.visible = false
	if not Game.flags.has(StoryAct1.FROGGLE_FLAG):
		Game.flags.append(StoryAct1.FROGGLE_FLAG)
	print("[popple] story flag %s (tutorial done)" % StoryAct1.FROGGLE_FLAG)
	var lines := StoryScript.fill_lines(StoryAct1.tutorial().get("done_lines", []), Game.hero_name())
	# v0.6.1: then Suzu runs up and gives you the Fox Kit (skipped if it already joined, e.g. older saves)
	if not Game.flags.has(StoryAct1.FOX_FLAG):
		lines.append_array(StoryScript.fill_lines(StoryAct1.tutorial().get("fox_gift_lines", []), Game.hero_name()))
		_spawn_suzu()
	if director:
		director.say_when_free(lines, func() -> void:
			_fox_gift()
			completed.emit()
			queue_free())
	else:
		completed.emit()
		queue_free()


## v0.6.1: Suzu (stand-in: the Sagiri girl sheet, as in the home town) walks up the dock with the Fox Kit at her
## heels while the gift lines play; the talk pauses the tree, so the walk-up runs in PROCESS_MODE_ALWAYS.
var _suzu: Node2D


func _spawn_suzu() -> void:
	if hero == null or not is_instance_valid(hero) or world == null:
		return
	var actors: Node = world.get_node_or_null("Actors")
	if actors == null:
		return
	_suzu = Node2D.new()
	_suzu.name = "Suzu"
	_suzu.process_mode = Node.PROCESS_MODE_ALWAYS
	var to := hero.global_position + Vector2(30, 0)
	_suzu.position = to + Vector2(90, 0)
	var spr := AnimatedSprite2D.new()
	HeroVisual.apply_to(spr, HeroVisual.resolve("girl", "sagiri"))
	SheetLoader.play_dir(spr, ["walk", "idle"], "w")
	_suzu.add_child(spr)
	var fox := AnimatedSprite2D.new()
	SheetLoader.apply_to(fox, "res://assets/sprites/v6/foxkit.png")
	SheetLoader.play_dir(fox, [SheetLoader.move_base(fox.sprite_frames), "idle"], "w")
	fox.position = Vector2(-16, 4)
	_suzu.add_child(fox)
	actors.add_child(_suzu)
	var tw := _suzu.create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_IDLE)
	tw.tween_property(_suzu, "position", to, 1.2)
	tw.tween_callback(func() -> void:
		SheetLoader.play_dir(spr, ["idle"], "w")
		SheetLoader.play_dir(fox, ["idle"], "w"))


## v0.6.1: Suzu's gift joins the party and follows you; the talk's SKIP still lands here, so it is never lost.
func _fox_gift() -> void:
	if _suzu and is_instance_valid(_suzu):  # she heads north; the fox stays as your companion
		var s := _suzu
		_suzu = null
		var tw := s.create_tween()
		tw.tween_property(s, "position", s.position + Vector2(0, -160), 1.6)
		tw.parallel().tween_property(s, "modulate:a", 0.0, 1.6)
		tw.tween_callback(s.queue_free)
		var fx: Node = s.get_child(1) if s.get_child_count() > 1 else null
		if fx:
			fx.queue_free()
	if Game.give_fox_gift():
		Events.toast.emit(String(StoryAct1.tutorial().get("fox_gift_toast", "Fox Kit joined you")))
		if world and world.has_method(&"respawn_companions"):
			world.call(&"respawn_companions")
		Events.levelups_ready.emit()  # the HUD refreshes its party line (and shows any queued cards)
