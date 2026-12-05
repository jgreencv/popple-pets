extends Node2D
## v0.6 story: the real-world home town (Kaiolu Bay, after school). Words in data/story/act1.json opening.home.
## A side-view street at dusk drawn in code (no new art needed): walk left / right with A / D, the arrows or the
## stick, or TAP anywhere on the street to walk there (tap a friend to walk up and talk). Two friends under the
## big tree show you the game "Popple" on their handhelds (HandheldCard). Then the lit door on the right ends the
## scene and the login night starts. Buttons (one tap each): SKIP > (ends a talk, or the whole scene) and
## SKIP TUTORIAL (straight to the Suiren docks with Froggle contracted, Game.apply_tutorial_skip).

const SPEED := 70.0
const TALK_RANGE := 34.0
const FRIEND_SETS := {"ollo": ["boy", "rillkin"], "suzu": ["girl", "sagiri"], "bram": ["boy", "iwabe"]}

var hero_x := 40.0
var target_x := -1.0  ## tap-to-walk target (-1 = none)
var _pending_friend := -1  ## walk up to this friend, then talk
var talked: Array[bool] = [false, false]
var _done := false
var _gone := false  ## a scene change was asked for (Game.goto_scene is not re-entrant)
var _t := 0.0
var _cam := 0.0
var _width := 900.0
var _ground := 200.0
var _friends_x: Array[float] = []
var _home: Dictionary
var _friends: Array = []
var _root: Control
var _stage: Control
var _actors: Node2D
var _hero: AnimatedSprite2D
var _fr_sprites: Array[AnimatedSprite2D] = []
var _goal: Label
var _hint: Label
var _skip: Button
var _skip_tut: Button
var _card: HandheldCard
var talk: StoryTalk
var _dir := "e"


func _ready() -> void:
	Game.current_scene = StoryAct1.HOME_SCENE
	_home = StoryScript.opening("home")
	_friends = _home.get("friends", [])
	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	_root = Control.new()
	_root.theme = UITheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_tap)
	ui.add_child(_root)
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.draw.connect(_draw_street)
	_root.add_child(_stage)
	_actors = Node2D.new()
	_root.add_child(_actors)
	for i in _friends.size():
		var spr := AnimatedSprite2D.new()
		var fid := String((_friends[i] as Dictionary).get("id", "ollo"))
		var look: Array = FRIEND_SETS.get(fid, ["boy", "hunfolk"])
		HeroVisual.apply_to(spr, HeroVisual.resolve(look[0], look[1]))
		SheetLoader.play_dir(spr, ["idle"], "w" if i == 0 else "sw")
		_actors.add_child(spr)
		_fr_sprites.append(spr)
	_hero = AnimatedSprite2D.new()
	HeroVisual.apply_to(_hero, HeroVisual.resolve(Game.hero, Game.race, Game.hero_class))
	SheetLoader.play_dir(_hero, ["idle"], "e")
	_actors.add_child(_hero)
	var fg := Control.new()  # street lamps and the near fence, in front of the actors
	fg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.draw.connect(func() -> void: _draw_front(fg))
	_root.add_child(fg)
	_goal = UITheme.label("", UITheme.GOLD)
	_goal.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.INK, 0.8), UITheme.GOLD, 0, 3))
	_root.add_child(_goal)
	_hint = UITheme.label("", UITheme.PAPER)
	_hint.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.INK, 0.72), Color(0, 0, 0, 0), 0, 3))
	_root.add_child(_hint)
	_skip = _button("SKIP >", skip)
	_skip_tut = _button("SKIP TUTORIAL", skip_tutorial)
	_card = HandheldCard.new()
	_card.visible = false
	_root.add_child(_card)
	talk = StoryTalk.new()
	add_child(talk)
	_layout()
	Layout.changed.connect(func(_m: String) -> void: _layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: _layout())
	_music("home_town")
	print("[popple] home town friends=%d" % _friends.size())
	talk.say(StoryScript.fill_lines(_home.get("arrive", []), Game.hero_name()))


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 22)
	b.pressed.connect(cb)
	_root.add_child(b)
	return b


static func _music(id: String) -> void:
	var m: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Music") if Engine.get_main_loop() is SceneTree else null
	if m and m.has_method(&"play"):
		m.call(&"play", id)


func _layout() -> void:
	var vs := Layout.size()
	var safe := Layout.safe()
	var port := Layout.is_portrait()
	_width = maxf(vs.x * 2.0, 760.0)
	_ground = roundf(safe.position.y + safe.size.y * (0.64 if port else 0.74))
	_friends_x = [_width * 0.46 - 12.0, _width * 0.46 + 46.0]  # either side of the big tree
	_skip.position = Vector2(safe.end.x - 62, safe.position.y + 6)
	_skip.size = Vector2(56, 22)
	_skip_tut.position = Vector2(safe.position.x + 6, safe.position.y + 6)
	_skip_tut.size = Vector2(0, 22)
	_goal.position = Vector2(safe.position.x + 6, safe.position.y + 34)
	_card.place(vs, safe, port)
	_update_goal()


func _update_goal() -> void:
	var g := ""
	if not talked[0] and not talked[1]:
		g = String(_home.get("goal_walk", ""))
	elif not (talked[0] and talked[1]):
		g = String(_home.get("goal_second", ""))
	else:
		g = String(_home.get("goal_home", ""))
	_goal.text = "GOAL  " + g
	if Game.wants_touch():
		_hint.text = "TAP THE STREET TO WALK\nTAP A FRIEND TO TALK"
	else:
		_hint.text = "A / D WALK    SPACE TALK"


func door_x() -> float:
	return _width - 46.0


func _process(delta: float) -> void:
	_t += delta
	var vs := Layout.size()
	var moving := 0.0
	if not talk.active and not _done:
		var ax := Input.get_axis(&"move_left", &"move_right")
		if absf(ax) > 0.2:
			target_x = -1.0
			_pending_friend = -1
			moving = signf(ax)
		elif target_x >= 0.0:
			var dx := target_x - hero_x
			if absf(dx) < 2.0:
				target_x = -1.0
				if _pending_friend >= 0:
					talk_to(_pending_friend)
			else:
				moving = signf(dx)
		hero_x = clampf(hero_x + moving * SPEED * delta, 16.0, _width - 16.0)
		if (talked[0] and talked[1]) and hero_x >= door_x() - 4.0:
			_leave()
	if moving != 0.0:
		_dir = "e" if moving > 0 else "w"
		SheetLoader.play_dir(_hero, ["walk"], _dir)
	else:
		SheetLoader.play_dir(_hero, ["idle"], _dir)
	_cam = clampf(hero_x - vs.x * 0.45, 0.0, _width - vs.x)
	_actors.position = Vector2(-roundf(_cam), 0)
	_hero.position = Vector2(roundf(hero_x), _ground)
	for i in _fr_sprites.size():
		_fr_sprites[i].position = Vector2(_friends_x[i], _ground - 2)
	var near := nearest_friend()
	_skip.text = "SKIP >"
	if not talk.active and not _done:
		if near >= 0:
			_hint.text = ("TAP %s TO TALK" if Game.wants_touch() else "SPACE  TALK TO %s") % String(_friends[near].get("name", ""))
		else:
			_update_goal()
	_hint.visible = not talk.active
	_goal.size = Vector2.ZERO  # shrink to the text
	_hint.size = Vector2.ZERO
	_hint.position = Vector2(roundf((vs.x - _hint.get_minimum_size().x) / 2.0), _ground + 26)
	_stage.queue_redraw()


func nearest_friend() -> int:
	for i in _friends_x.size():
		if absf(hero_x - _friends_x[i]) <= TALK_RANGE and i < _friends.size():
			return i
	return -1


## Walk up to a friend (if not there yet) and talk. Public so the shots can drive it.
func talk_to(i: int) -> void:
	if talk.active or _done or i < 0 or i >= _friends.size():
		return
	if absf(hero_x - _friends_x[i]) > TALK_RANGE:
		_pending_friend = i
		target_x = _friends_x[i] - 30.0 if hero_x < _friends_x[i] else _friends_x[i] + 30.0
		return
	_pending_friend = -1
	target_x = -1.0
	if absf(hero_x - _friends_x[i]) < 26.0:  # step back a little so the two figures do not overlap
		hero_x = _friends_x[i] - 28.0 if hero_x < _friends_x[i] else _friends_x[i] + 28.0
	_dir = "e" if _friends_x[i] > hero_x else "w"
	var fr: Dictionary = _friends[i]
	_card.show_for(fr.get("handheld", {}))
	SheetLoader.play_dir(_fr_sprites[i], ["idle"], "w" if _friends_x[i] > hero_x else "e")
	talk.say(StoryScript.fill_lines(fr.get("lines", []), Game.hero_name()), func() -> void:
		_card.visible = false
		talked[i] = true
		_update_goal())


func _leave() -> void:
	if _done:
		return
	_done = true
	talk.say(StoryScript.fill_lines(_home.get("leave", []), Game.hero_name()), _finish)


func _finish() -> void:
	if _gone:  # a second tap on SKIP while the screen fades must not change scene twice
		return
	_gone = true
	if not Game.flags.has(StoryAct1.HOME_FLAG):
		Game.flags.append(StoryAct1.HOME_FLAG)
	print("[popple] home town done: to the login night")
	Game.goto_scene(StoryAct1.LOGIN_SCENE, false)


## SKIP >: during a talk, end the talk; otherwise end the scene.
func skip() -> void:
	if _gone:
		return
	if talk.active:
		talk.skip()
		return
	_done = true
	_finish()


## SKIP TUTORIAL: straight to the Suiren docks with Froggle contracted.
func skip_tutorial() -> void:
	if _gone:
		return
	_gone = true
	_done = true
	talk.active = false
	talk.visible = false
	Game.apply_tutorial_skip()
	Game.flags = StoryAct1.with_tutorial_skipped(Game.flags)  # the whole Suiren chain; the road north is open
	print("[popple] home town: tutorial skipped, to the Suiren docks")
	Game.goto_scene(Game.WORLD_SCENE)


func _on_tap(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if talk.active or _done:
		return
	var wx: float = ev.position.x + _cam
	for i in _friends_x.size():
		if absf(wx - _friends_x[i]) < 14.0 and ev.position.y > _ground - 50 and ev.position.y < _ground + 8:
			talk_to(i)
			_root.accept_event()
			return
	if talked[0] and talked[1] and absf(wx - door_x()) < 18.0:
		target_x = door_x()
	else:
		target_x = clampf(wx, 16.0, _width - 16.0)
	_pending_friend = -1
	_root.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if talk.active or _done or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_ESCAPE:
		skip()
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"confirm") or event.is_action_pressed(&"ui_accept"):
		var n := nearest_friend()
		if n >= 0:
			talk_to(n)
		elif talked[0] and talked[1] and absf(hero_x - door_x()) < 40.0:
			_leave()
	else:
		return
	get_viewport().set_input_as_handled()


# ---------- drawing (scrolls with _cam) ----------

func _draw_street() -> void:
	var c := _stage
	var vs := c.size
	var g := _ground
	var off := -roundf(_cam)
	# dusk sky: lavender zenith to peach horizon
	var bands := 20
	for i in bands:
		var t := float(i) / bands
		c.draw_rect(Rect2(0, g * 0.8 * t, vs.x, g * 0.8 / bands + 1), Color("4b3a78").lerp(Color("f2a98a"), t))
	var sea_y := roundf(g * 0.62)
	c.draw_rect(Rect2(0, sea_y, vs.x, g - sea_y), Color("e59b84"))
	# far sea and a low sun (slow parallax)
	var sun := Vector2(vs.x * 0.7 - _cam * 0.08, sea_y - 6)
	c.draw_circle(sun, 14, Color("ffe1a0"))
	c.draw_rect(Rect2(0, sea_y, vs.x, g - sea_y), Color("7a6fa8", 0.85))
	for k in 6:
		c.draw_rect(Rect2(sun.x - 12 + k * 2, sea_y + 3 + k * 4, 24 - k * 4, 1), Color("ffd59a", 0.7 - k * 0.1))
	# far ridge
	var pts := PackedVector2Array([Vector2(0, sea_y)])
	for k in 13:
		var x := k * vs.x / 12.0
		pts.append(Vector2(x, sea_y - 10 - 12 * absf(sin(k * 1.3 + _cam * 0.002))))
	pts.append(Vector2(vs.x, sea_y))
	c.draw_colored_polygon(pts, Color("6a5a90"))
	# houses along the street (parallax 0.6), lit windows
	var hp := -_cam * 0.6
	var hx := fmod(hp, 90.0) - 90.0
	var idx := int(floor(-hp / 90.0)) - 1
	while hx < vs.x + 90.0:
		var hh := 38.0 + float((idx * 37) % 3) * 9.0
		var col: Color = [Color("8a6f9e"), Color("a77f8f"), Color("7f7aa6")][absi(idx) % 3]
		c.draw_rect(Rect2(hx + 6, g - 26 - hh, 70, hh), col)
		c.draw_colored_polygon(PackedVector2Array([Vector2(hx, g - 26 - hh), Vector2(hx + 41, g - 44 - hh), Vector2(hx + 82, g - 26 - hh)]), Color("5a4572"))
		for wv in 2:
			c.draw_rect(Rect2(hx + 16 + wv * 30, g - 18 - hh + 10, 10, 8), Color("ffd27a", 0.85))
		hx += 90.0
		idx += 1
	# school yard: fence and the big tree
	var tree_x := _width * 0.46 + 17.0 + off  # between the two friends
	c.draw_rect(Rect2(tree_x - 5, g - 62, 10, 62), Color("5a3a3a"))
	for k in 7:
		var a := float(k) / 7.0 * TAU
		c.draw_circle(Vector2(tree_x + cos(a) * 30, g - 78 + sin(a) * 14), 22, Color("3f6a5a"))
	c.draw_circle(Vector2(tree_x, g - 86), 26, Color("4f7d62"))
	for k in 18:
		c.draw_rect(Rect2(tree_x - 40 + fmod(k * 23.0, 80.0), g - 100 + fmod(k * 13.0, 36.0), 2, 2), Color("ffb7c8", 0.9))
	# sidewalk and road
	c.draw_rect(Rect2(0, g, vs.x, vs.y - g), Color("5d5470"))
	c.draw_rect(Rect2(0, g, vs.x, 3), Color("8a80a0"))
	c.draw_rect(Rect2(0, g + 22, vs.x, vs.y - g - 22), Color("3e3852"))
	var dash := fmod(off, 40.0)
	while dash < vs.x:
		c.draw_rect(Rect2(dash, g + 40, 18, 2), Color("d8d0e8", 0.6))
		dash += 40.0
	# home: the lit door at the right end
	var dx := door_x() + off
	c.draw_rect(Rect2(dx - 34, g - 70, 76, 70), Color("8f6f86"))
	c.draw_colored_polygon(PackedVector2Array([Vector2(dx - 40, g - 70), Vector2(dx + 4, g - 92), Vector2(dx + 48, g - 70)]), Color("54406a"))
	var lit := talked[0] and talked[1]
	c.draw_rect(Rect2(dx - 8, g - 30, 18, 30), Color("ffcf7a") if lit else Color("4a3a50"))
	c.draw_rect(Rect2(dx + 18, g - 54, 14, 12), Color("ffd27a", 0.9))
	if lit:
		c.draw_circle(Vector2(dx + 1, g - 16), 22.0 + sin(_t * 3.0) * 2.0, Color("ffd27a", 0.12))
		c.draw_rect(Rect2(dx - 1, g - 46 + sin(_t * 4.0) * 2.0, 4, 8), UITheme.GOLD)
	# talk marks over friends not yet talked to
	for i in _friends_x.size():
		if i < talked.size() and not talked[i]:
			var mx := _friends_x[i] + off
			var my := g - 58 + roundf(sin(_t * 4.0 + i) * 2.0)
			c.draw_rect(Rect2(mx - 3, my - 9, 6, 11), UITheme.INK)
			c.draw_rect(Rect2(mx - 2, my - 8, 4, 6), UITheme.GOLD)
			c.draw_rect(Rect2(mx - 2, my - 1, 4, 2), UITheme.GOLD)


func _draw_front(c: Control) -> void:
	var off := -roundf(_cam)
	var g := _ground
	var x := fmod(off, 160.0) + 60.0
	while x < c.size.x + 20:
		c.draw_rect(Rect2(x, g - 84, 3, 104), Color("2e2840"))
		c.draw_rect(Rect2(x - 6, g - 86, 12, 3), Color("2e2840"))
		c.draw_circle(Vector2(x + 1, g - 80), 10, Color("ffd27a", 0.18))
		c.draw_rect(Rect2(x - 3, g - 83, 8, 4), Color("ffe6a8"))
		x += 160.0
