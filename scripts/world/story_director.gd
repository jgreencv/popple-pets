class_name StoryDirector
extends Node
## v0.5 story play in Suiren: Act 1 scene 1, "Waking in Suiren" (rules and text in StoryAct1).
## The world adds one of these. It owns:
##   - the wake-up beat on the docks after the crossing (once, StoryAct1.WOKE_FLAG),
##   - the Lantern Keeper, a dock-keeper NPC you talk to (Space / pad A / the ACT button),
##   - the goal line under the HUD card (GOAL 2/4 ...),
##   - the step flags (talked, mounted), and the "Act 1, scene 2 unlocked" beat when the chain is done.
## Dialogue and the beat pause the tree (the touch overlay hides) and advance with ONE tap / click / key.
## v0.6 story: the chain is froggle > talk > mount > explore > hollows. This node also adds the Froggle Light
## Contract tutorial (scripts/story/froggle_tutorial.gd), the three lantern marks (suiren_spots.gd) and the first
## Hollows run-in (hollows_encounter.gd); the road-open card shows once act1_hollows_met is set.
## Positions: the world's StoryMarkers/<id> Marker2D when the environment farm adds them, else FALLBACK.

## World pixels in scenes/world/suiren_docks.tscn, used until StoryMarkers exists.
const FALLBACK := {"froggle": Vector2(200, 384), "spot_bridge": Vector2(1008, 340), "spot_house": Vector2(800, 330),
	"spot_dojo": Vector2(480, 830), "hollows": Vector2(1760, 390), "north_gate": Vector2(1760, 340)}

const TALK_RANGE := 30.0
const CHAR_TIME := 0.022
const KEEPER_OFFSET := Vector2(64, -6)  ## from the player spawn on the docks

var world: Node
var hero: Hero
var keeper: Node2D
var _ui: CanvasLayer
var _root: Control
var _goal: Control
var _prompt: Label
var _catch: Control  ## full-screen tap catcher while a dialogue or the beat is up
var _box: PanelContainer
var _who: Label
var _text: Label
var _more: Label
var _skip: Button  ## one-tap SKIP for a talk of two lines or more (Esc on keys)
var _beat: PanelContainer
var _beat_body: Label
var _beat_ok: Label
var _lines: Array = []
var _line := 0
var _shown := 0.0
var _mode := ""  ## "" | talk | beat
var _on_done: Callable
var _open_t := 0.0
var _check_t := 0.0
var tutorial: FroggleTutorial
var area_id := "suiren"  ## v0.6: other towns use StoryDirector.attach(world, hero, area_id, spawn)
var spots: SuirenSpots
var hollows: HollowsEncounter


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.mounted.connect(func(_id: String) -> void: _flag(StoryAct1.MOUNTED_FLAG))
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_root = Control.new()
	_root.theme = UITheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)
	_goal = Control.new()
	_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_goal.draw.connect(_draw_goal)
	_root.add_child(_goal)
	_prompt = UITheme.label("", Color("fff3c8"))
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_prompt)
	_catch = Control.new()
	_catch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.visible = false
	_catch.gui_input.connect(_on_catch_input)
	_catch.draw.connect(func() -> void:
		if _mode == "beat":
			_catch.draw_rect(Rect2(Vector2.ZERO, _catch.size), Color(UITheme.INK, 0.6)))
	_root.add_child(_catch)
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", UITheme.card(UITheme.LANTERN, 0.94))
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_box.add_child(col)
	_who = UITheme.label("", UITheme.GOLD, 1, true)
	col.add_child(_who)
	_text = UITheme.label("", UITheme.PAPER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_text)
	_more = UITheme.label("", Color(UITheme.MUTED, 0.9))
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_more)
	_box.visible = false
	_root.add_child(_box)
	_skip = Button.new()
	_skip.text = "SKIP >"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.custom_minimum_size = Vector2(56, 22)
	_skip.size = Vector2(56, 22)
	_skip.visible = false
	_skip.pressed.connect(skip_talk)
	_root.add_child(_skip)  # after the catcher, so it gets its own tap
	_build_beat()
	ignore_mouse(_box)
	ignore_mouse(_beat)
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	_layout()


## v0.6: one line for each area_*.gd of the environment farm. Adds a director to `w` that plays the town's
## arrival beat once (act1_arrive_<id>) and shows the goal line. Suiren (the docks scene) keeps its full chain.
static func attach(w: Node, h: Hero, p_area: String, spawn: Vector2) -> StoryDirector:
	var d := StoryDirector.new()
	d.name = "Story"
	d.area_id = p_area
	w.add_child(d)
	d.bind(w, h, spawn)
	return d


## Called by the world once the hero exists.
func bind(w: Node, h: Hero, spawn: Vector2) -> void:
	world = w
	hero = h
	if area_id != "suiren":
		var lines := TownBeats.pending_arrival(area_id, Game.flags, Game.hero_name())
		if not lines.is_empty():
			(func() -> void:
				_flag(StoryScript.arrival_flag(area_id))
				say(lines)).call_deferred()
		return
	_spawn_keeper(spawn + KEEPER_OFFSET, w.get_node("Actors"))
	# v0.6: the three lantern marks
	var list: Array = []
	for sd in StoryAct1.spots():
		var d: Dictionary = (sd as Dictionary).duplicate()
		d["pos"] = marker("spot_" + String(d.get("id", "")))
		list.append(d)
	spots = SuirenSpots.new()
	spots.name = "StorySpots"
	spots.setup(self, h, list)
	w.get_node("Actors").add_child(spots)
	if Game.flags.has(StoryAct1.CROSSED_FLAG) and not Game.flags.has(StoryAct1.WOKE_FLAG) and Game.dream_pending == "":
		(func() -> void:
			_flag(StoryAct1.WOKE_FLAG)
			var lines := StoryAct1.wake_lines(Game.hero_name())
			if StoryAct1.in_tutorial(Game.flags):
				_start_tutorial()
				lines.append_array(StoryScript.fill_lines(StoryAct1.tutorial().get("intro_lines", []), Game.hero_name()))
			say(lines, _goal_toast)).call_deferred()
	elif StoryAct1.in_tutorial(Game.flags):
		_start_tutorial.call_deferred()  # a save made mid-tutorial (or a world entered without the opening)


## A story position by id: the world's StoryMarkers/<id> if the environment farm placed it, else FALLBACK.
func marker(id: String) -> Vector2:
	if world and world.has_node("StoryMarkers/" + id):
		return (world.get_node("StoryMarkers/" + id) as Node2D).global_position
	return FALLBACK.get(id, Vector2.ZERO)


func _goal_toast() -> void:
	var cur := StoryAct1.current(Game.flags, Game.contracted.size(), Game.dojos_beaten)
	if cur != "":
		Events.toast.emit("Goal: " + String(StoryAct1.step(cur).get("short", "")))


func _start_tutorial() -> void:
	if tutorial != null or not StoryAct1.in_tutorial(Game.flags):
		return
	tutorial = FroggleTutorial.new()
	tutorial.name = "FroggleTutorial"
	tutorial.setup(world, hero, self, marker("froggle"))
	add_child(tutorial)
	tutorial.show_card()
	tutorial.completed.connect(func() -> void:
		tutorial = null
		_goal_toast()
		_goal.queue_redraw())


## The current dialogue mode: "" (free), "talk" or "beat". Story helpers wait for "".
func mode() -> String:
	return _mode


## Public flag setter for the story helpers (redraws the goal line).
func flag(f: String) -> void:
	_flag(f)


## say(), but waits until no other talk or beat is up and the tree is running.
func say_when_free(lines: Array, done: Callable = Callable()) -> void:
	while _mode != "" or get_tree().paused:
		await get_tree().create_timer(0.2, true).timeout
	say(lines, done)


## For the environment farm: an exit from Suiren calls this when StoryAct1.road_open(Game.flags) is false.
func say_road_closed() -> void:
	var hint: Dictionary = StoryScript.section("suiren_chain").get("keeper_hint", {})
	var cur := StoryAct1.current(Game.flags)
	var line := String(hint.get(cur, "")) if cur != "" else ""
	if line == "":
		line = "Not yet. Something in Suiren still needs you."
	say([["", StoryScript.fill(line, Game.hero_name())]])


func _spawn_hollows() -> void:
	if hollows != null:
		return
	hollows = HollowsEncounter.new()
	hollows.name = "Hollows"
	hollows.setup(self, world, hero, marker("hollows"))
	world.get_node("Actors").add_child(hollows)


func _flag(f: String) -> void:
	if not Game.flags.has(f):
		Game.flags.append(f)
		print("[popple] story flag ", f)
		_goal.queue_redraw()
		if StoryAct1.pays_xp(f) and Game.has_method(&"award_story_xp"):  # v06-story: integrator hook
			Game.award_story_xp(-1, f)



# ---------- the Lantern Keeper ----------

func _spawn_keeper(at: Vector2, actors: Node) -> void:
	keeper = Node2D.new()
	keeper.name = "LanternKeeper"
	keeper.position = at
	var shadow := Polygon2D.new()
	var pts := PackedVector2Array()
	for k in 12:
		pts.append(Vector2(cos(TAU * k / 12.0) * 8.0, sin(TAU * k / 12.0) * 3.0))
	shadow.polygon = pts
	shadow.color = Color(0.1, 0.05, 0.16, 0.35)
	keeper.add_child(shadow)
	var spr := AnimatedSprite2D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/flash.gdshader")
	spr.material = mat
	HeroVisual.apply_to(spr, HeroVisual.resolve("girl", "yomayu"))
	SheetLoader.play_dir(spr, ["idle"], "w")
	keeper.add_child(spr)
	# a paper lantern on a staff, drawn in code (placeholder until the NPC sheet exists)
	var staff := Node2D.new()
	staff.position = Vector2(-11, 0)
	staff.draw.connect(func() -> void:
		staff.draw_line(Vector2(0, 0), Vector2(0, -34), Color("3a2a2a"), 1.0)
		staff.draw_line(Vector2(0, -34), Vector2(-5, -34), Color("3a2a2a"), 1.0)
		staff.draw_rect(Rect2(-9, -33, 7, 9), Color("ffb466"))
		staff.draw_rect(Rect2(-9, -33, 7, 1), Color("fff0c8"))
		staff.draw_rect(Rect2(-9, -25, 7, 1), Color("b8443a")))
	keeper.add_child(staff)
	var glow := FX.carry_light(staff, 0.8, 0.8, -28)
	glow.color = Color("ffd9a8")
	glow.position.x = -5
	var lt: Node = get_node_or_null("/root/Lighting")  # v0.6: lights go through the Lighting autoload
	if lt and lt.has_method(&"adopt_light"):
		lt.call(&"adopt_light", glow, &"lantern")
	var mark := Node2D.new()
	mark.name = "Mark"
	mark.z_index = 20
	mark.position = Vector2(0, -52)
	mark.draw.connect(func() -> void:
		if Game.flags.has(StoryAct1.TALKED_FLAG):
			return
		mark.draw_rect(Rect2(-3, -9, 6, 11), UITheme.INK)
		mark.draw_rect(Rect2(-2, -8, 4, 6), UITheme.GOLD)
		mark.draw_rect(Rect2(-2, -1, 4, 2), UITheme.GOLD))
	keeper.add_child(mark)
	actors.add_child(keeper)


func near_keeper() -> bool:
	return hero != null and keeper != null and hero.global_position.distance_to(keeper.global_position) <= TALK_RANGE


func talk_to_keeper() -> void:
	var lines := StoryAct1.keeper_lines(Game.flags, Game.contracted.size(), Game.dojos_beaten, Game.hero_name())
	say(lines, func() -> void:
		var first := not Game.flags.has(StoryAct1.TALKED_FLAG)
		_flag(StoryAct1.TALKED_FLAG)
		if first:
			Events.toast.emit("Goal: " + String(StoryAct1.step(StoryAct1.current(Game.flags, Game.contracted.size(), Game.dojos_beaten)).get("short", "")))
		keeper.get_node("Mark").queue_redraw())


# ---------- dialogue ----------

## Shows [[speaker, text], ...] one line at a time; `done` runs after the last line.
func say(lines: Array, done: Callable = Callable()) -> void:
	if lines.is_empty() or _mode != "":
		return
	_lines = lines
	_line = 0
	_on_done = done
	_mode = "talk"
	_open()
	_box.visible = true
	_skip.visible = lines.size() > 1
	_show_line()


func _open() -> void:
	_open_t = 0.0
	var hd: Object = world.get(&"hud") if world else null  # v06-story: hide a level-up card under the talk
	if hd and hd.has_method(&"story_hold"):
		hd.call(&"story_hold")
	_catch.visible = true
	_catch.queue_redraw()
	_prompt.text = ""
	if hero:
		hero.input_locked = true
	get_tree().paused = true


func _close() -> void:
	_mode = ""
	_catch.visible = false
	_box.visible = false
	_skip.visible = false
	_beat.visible = false
	get_tree().paused = false
	var cb := _on_done
	_on_done = Callable()
	if cb.is_valid():
		cb.call()
	_goal.queue_redraw()
	await get_tree().create_timer(0.15).timeout  # let the closing key go before the field reads input
	if hero and _mode == "":
		hero.input_locked = false


func _show_line() -> void:
	var who := String(_lines[_line][0])
	_who.text = who
	_who.visible = who != ""
	_text.text = String(_lines[_line][1])
	_text.visible_characters = 0
	_shown = 0.0
	_more.text = ("TAP" if Game.wants_touch() else "SPACE") + ("  >" if _line + 1 < _lines.size() else "  OK")


## One tap / key: finish the line, next line, or close. Public so tests can drive it.
func advance() -> void:
	match _mode:
		"talk":
			if _shown < _text.text.length():
				_shown = _text.text.length()
				_text.visible_characters = -1
				return
			_line += 1
			if _line < _lines.size():
				_show_line()
			else:
				_close()
		"beat":
			if _open_t > 0.5:
				_close()


## The SKIP button / Esc: end the whole talk at once (its `done` still runs, so no flag or fight is lost).
func skip_talk() -> void:
	if _mode == "talk" and _open_t > 0.15:
		_close()


func _on_catch_input(ev: InputEvent) -> void:
	# touch = emulated mouse. Act on the release: hiding this control on the press left Godot's mouse focus on a
	# hidden control, and every later tap was dropped (the unlock beat could not be closed by touch).
	if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		advance()
		_catch.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if _mode == "":
		return
	if not event.is_pressed() or event.is_echo():
		return
	if _mode == "talk" and (event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel")):
		skip_talk()  # Esc / pad Start: skip the whole talk
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack") \
			or event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		advance()
		get_viewport().set_input_as_handled()


# ---------- the exit test ----------

func _process(delta: float) -> void:
	_open_t += delta
	if _mode == "talk" and _shown < _text.text.length():
		_shown = minf(_text.text.length(), _shown + delta / CHAR_TIME)
		_text.visible_characters = int(_shown)
	if hero == null or _mode != "":
		return
	var free := not hero.input_locked and not get_tree().paused
	var near := near_keeper()
	_prompt.text = (("ACT  Talk" if Game.wants_touch() else "Space  Talk") if near and free else "")
	if free and near and Input.is_action_just_pressed(&"interact"):
		talk_to_keeper()
		return
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.5
		_goal.queue_redraw()
		if area_id == "suiren" and StoryAct1.hollows_ready(Game.flags) and hollows == null:
			_spawn_hollows()
		# v0.6: the road opens after the Hollows run-in (HOLLOWS_FLAG); the card shows once (SCENE2_FLAG)
		if free and Game.dream_pending == "" and Game.flags.has(StoryAct1.HOLLOWS_FLAG) and not Game.flags.has(StoryAct1.SCENE2_FLAG):
			show_unlock()
		elif free and Game.dream_pending == "" and area_id != "suiren":
			_check_ren()


## A Ren beat that plays by itself in this town once its `requires_flag` is set (act1.json "ren"): in v0.6 the
## Lantern Hall in town_10 after the barge (act1_ren_lantern_barge), which hands over Ren's lantern (no skyships: Jerome, Dec 17).
## If the environment farm places StoryMarkers/<beat id> (e.g. `lantern_hall`) it plays when the hero walks there;
## without the marker it plays as soon as the town is entered.
func _check_ren() -> void:
	var lead: Popple = Game.party.lead() if Game.party != null else null
	var rb := TownBeats.pending_ren(area_id, Game.flags, Game.hero_name(), lead.display_name() if lead != null else "your Popple")
	if rb.is_empty():
		return
	var id := String(rb["id"])
	if world and world.has_node("StoryMarkers/" + id) and hero.global_position.distance_to(marker(id)) > 70.0:
		return
	_flag(StoryScript.ren_flag(id))
	say(rb["lines"], func() -> void:
		if id == StoryAct1.TICKET_BEAT:
			Events.toast.emit("Ren's lantern received")
		Game.save_game())


## The exit test is passed: set the flag, show the beat, save.
func show_unlock() -> void:
	if _mode != "":
		return
	_flag(StoryAct1.SCENE2_FLAG)
	print("[popple] act 1 scene 2 unlocked")
	_mode = "beat"
	_on_done = func() -> void:
		Game.save_game()
		Events.toast.emit(String(StoryAct1.hollows().get("road_open_title", StoryAct1.UNLOCK_TITLE)).capitalize())
	_open()
	_beat.visible = true
	_beat.modulate.a = 0.0
	create_tween().tween_property(_beat, "modulate:a", 1.0, 0.35)
	_layout()
	_layout.call_deferred()  # again once the wrapped body label knows its width (else the card grows tall)


func _build_beat() -> void:
	_beat = PanelContainer.new()
	_beat.add_theme_stylebox_override("panel", UITheme.card(UITheme.GOLD, 0.96))
	_beat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_beat.add_child(v)
	var a := UITheme.label("POPPLE PETS  ·  ACT 1", UITheme.MUTED)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var star := Control.new()
	star.custom_minimum_size = Vector2(0, 18)
	star.draw.connect(func() -> void:
		var c := Vector2(star.size.x / 2.0, 9)
		star.draw_circle(c, 9, Color("6fc8ff", 0.2))
		var pts := PackedVector2Array()
		for k in 8:
			var ang := -PI / 2.0 + PI * k / 4.0
			pts.append(c + Vector2(cos(ang), sin(ang)) * (7.0 if k % 2 == 0 else 2.5))
		star.draw_colored_polygon(pts, Color("dff4ff")))
	v.add_child(star)
	var t := UITheme.label(String(StoryAct1.hollows().get("road_open_title", StoryAct1.UNLOCK_TITLE)), UITheme.GOLD, 1, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var b := UITheme.label(StoryAct1.unlock_body(), UITheme.PAPER)
	_beat_body = b
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	var ok := UITheme.label("TAP TO CONTINUE", UITheme.LANTERN)
	_beat_ok = ok
	ok.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ok)
	_beat.visible = false
	_root.add_child(_beat)


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	var w := minf(400.0, vs.x - 16.0)
	_box.custom_minimum_size = Vector2(w, 50)
	_box.size = Vector2(w, 0)
	_text.custom_minimum_size = Vector2(w - 12, 0)
	_box.position = Vector2(roundf((vs.x - w) / 2.0), safe.end.y - (110 if port else 64))
	_prompt.size = Vector2(vs.x, 10)
	_prompt.position = Vector2(0, safe.position.y + safe.size.y * (0.5 if port else 0.62))
	var bw := minf(300.0, vs.x - 30.0)
	_beat.custom_minimum_size = Vector2(bw, 0)
	_beat_body.custom_minimum_size = Vector2(bw - 12, 0)
	_beat_ok.text = "TAP TO CONTINUE" if Game.wants_touch() else "SPACE TO CONTINUE"
	_beat_body.size = Vector2(bw - 12, 0)
	_beat.size = Vector2(bw, 0)
	_beat.reset_size()
	_beat.position = Vector2(roundf((vs.x - bw) / 2.0), roundf(vs.y * (0.3 if port else 0.24)))
	# v0.6 walk: SKIP sits on the talk box's top-right corner, not the screen corner, where the area name banner
	# and the level-up card came down over it on a town arrival
	_skip.position = Vector2(_box.position.x + w - _skip.size.x, _box.position.y - _skip.size.y - 2)
	_goal.queue_redraw()


## The goal line for this area: the Suiren chain only in Suiren, else the per-town goal (StoryAct1.area_goal_line).
func goal_text() -> String:
	return StoryAct1.area_goal_line(area_id, Game.flags, Game.contracted.size(), Game.dojos_beaten, Game.dream_seen)


## The goal chip under the HUD card (left), so the current step is always in view.
func _draw_goal() -> void:
	var line := goal_text()
	if line == "" or _mode == "beat":
		return
	# v0.6 nav: the tip card (HintCard) now sits under the goal chip in both orientations, so the chip stays. Hiding
	# it here only took effect on the next redraw, and nothing redrew it when the card faded.
	var s := Layout.safe()
	var port := Layout.is_portrait()
	if port:
		line = line.trim_prefix("GOAL ")  # the narrow screen keeps "2/5  Talk to the Lantern Keeper"
	var f := UITheme.font()
	var tw := UITheme.text_width(line)
	var maxw := Layout.size().x * (0.5 if port else 0.5)
	if tw > maxw:
		while line.length() > 4 and UITheme.text_width(line + "..") > maxw:
			line = line.substr(0, line.length() - 1)
		line += ".."
		tw = UITheme.text_width(line)
	# landscape: left, under the party line and the toast. Portrait: right, under the II / BAG / SCROLL row
	# (on the left it sat on top of the party line, and one row lower on top of the toast).
	var p := Vector2(s.end.x - 4 - (tw + 14), s.position.y + 43) if port else s.position + Vector2(4, 58)
	_goal.draw_rect(Rect2(p, Vector2(tw + 14, 12)), Color(UITheme.INK, 0.78))
	_goal.draw_rect(Rect2(p, Vector2(2, 12)), UITheme.GOLD)
	_goal.draw_string(f, p + Vector2(8, 9), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD)



## Containers default to PASS and swallow taps meant for the catcher behind them: make the cards see-through.
static func ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		ignore_mouse(ch)
