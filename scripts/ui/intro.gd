extends Node2D
## Opening (after New Game): the Suiren docks at dusk as a slow-panning backdrop, a few lines of premise in the pixel font
## (soft fade, typewriter), then character creation: the hero pick (boy or girl), a race, a starting class
## (CreationPanel). Any key skips the text; the picks always show.
## PLACEHOLDER STORY: the premise below is a stand-in so the flow can be built and tested. Jerome writes the real one.

## [PLACEHOLDER: Jerome] one entry per card
const LINES := [
	"Every dusk, the lanterns of Suiren wake the Popples of the tide.",
	"For a hundred years the five dojos kept the bond between tamers and Popples.",
	"This year the tide came in wrong. The Popples grew wary, the dojos went quiet.",
	"A young tamer steps off the evening ferry, with two small friends and an empty scroll...",
]
const CHAR_TIME := 0.03
const HOLD := 1.6

var _cam: Camera2D
var _ui: CanvasLayer
var _text: Label
var _tag: Label
var _shade: ColorRect
var _line := 0
var _shown := 0.0
var _hold := 0.0
var _phase := "text"  ## text | pick | create | go
var _create: CreationPanel
var _skip: Label
var _t := 0.0
var _choice := 0
var _cards: Array[PanelContainer] = []
var _sprites: Array[AnimatedSprite2D] = []
var _pick_root: Control
var _band: Control


func _ready() -> void:
	Game.current_scene = Game.INTRO_SCENE
	var docks: Node = load(Game.WORLD_SCENE).instantiate()
	docks.set_script(null)  # just the painted map: no hero, HUD or spawns
	add_child(docks)
	var size: Vector2 = Vector2(1920, 1152)
	_cam = Camera2D.new()
	_cam.position = Vector2(520, 820)
	_cam.limit_left = 0
	_cam.limit_top = 0
	_cam.limit_right = int(size.x)
	_cam.limit_bottom = int(size.y)
	add_child(_cam)
	_cam.make_current()
	create_tween().tween_property(_cam, "position", Vector2(1100, 640), 26.0).set_trans(Tween.TRANS_SINE)
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)
	_shade = ColorRect.new()
	_shade.color = Color(0.1, 0.07, 0.16, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_shade)
	var bars := Control.new()
	bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.draw.connect(func() -> void:
		bars.draw_rect(Rect2(0, 0, 480, 24), UITheme.INK)
		bars.draw_rect(Rect2(0, 246, 480, 24), UITheme.INK))
	root.add_child(bars)
	var band := Control.new()
	_band = band
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.draw.connect(func() -> void:
		for i in 8:
			var a := 0.5 * (1.0 - i / 8.0)
			band.draw_rect(Rect2(0, 104 - i * 3, 480, 3), Color(UITheme.INK, a))
			band.draw_rect(Rect2(0, 146 + i * 3, 480, 3), Color(UITheme.INK, a))
		band.draw_rect(Rect2(0, 104, 480, 42), Color(UITheme.INK, 0.55)))
	root.add_child(band)
	_text = UITheme.label("", UITheme.PAPER)
	_text.position = Vector2(60, 112)
	_text.size = Vector2(360, 40)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_text)
	_tag = UITheme.label("PLACEHOLDER STORY", Color(UITheme.MUTED, 0.6))
	_tag.position = Vector2(6, 8)
	root.add_child(_tag)
	_skip = UITheme.label("TAP TO SKIP" if Game.wants_touch() else "ANY KEY TO SKIP", UITheme.MUTED)
	_skip.position = Vector2(480 - 6 - UITheme.text_width(_skip.text), 254)
	root.add_child(_skip)
	_pick_root = Control.new()
	_pick_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick_root.visible = false
	root.add_child(_pick_root)
	_build_pick()
	_create = CreationPanel.new()
	_create.visible = false
	root.add_child(_create)
	_create.done.connect(_on_created)
	_create.back.connect(func() -> void:
		_phase = "pick"
		_pick_root.visible = true
		_tag.visible = true)


func _process(delta: float) -> void:
	_t += delta
	if _phase != "text":
		return
	var full: String = LINES[_line].to_upper()
	if _shown < full.length():
		_shown += delta / CHAR_TIME
		_text.text = full.substr(0, int(_shown))
		_text.modulate.a = minf(1.0, _text.modulate.a + delta * 4.0)
	else:
		_hold += delta
		if _hold > HOLD:
			_text.modulate.a -= delta * 3.0
			if _text.modulate.a <= 0.0:
				_next_line()


func _next_line() -> void:
	_line += 1
	_shown = 0.0
	_hold = 0.0
	_text.text = ""
	_text.modulate.a = 0.0
	if _line >= LINES.size():
		_to_pick()


func _to_pick() -> void:
	if _phase != "text":
		return
	_phase = "pick"
	_text.visible = false
	_band.visible = false
	_pick_root.visible = true
	_skip.visible = false
	_pick_root.modulate.a = 0.0
	create_tween().tween_property(_pick_root, "modulate:a", 1.0, 0.3)


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) or (event is InputEventJoypadButton and event.pressed)
	if not pressed:
		return
	if _phase == "text":
		if _t > 0.2:
			get_viewport().set_input_as_handled()
			_to_pick()
		return
	if _phase != "pick" or _pick_root.modulate.a < 0.5:
		return
	if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		_choice = 0
		_refresh()
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		_choice = 1
		_refresh()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack"):
		_start()


func _build_pick() -> void:
	var h := UITheme.label("WHO STEPS OFF THE FERRY?", UITheme.GOLD, 2)
	h.position = Vector2(0, 40)
	h.size = Vector2(480, 20)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pick_root.add_child(h)
	var heroes := ["boy", "girl"]
	for i in 2:
		var card := PanelContainer.new()
		card.position = Vector2(150 + i * 100, 74)
		card.custom_minimum_size = Vector2(80, 112)
		card.gui_input.connect(_on_card_input.bind(i))
		_pick_root.add_child(card)
		_cards.append(card)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(72, 104)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(holder)
		var spr := AnimatedSprite2D.new()
		HeroVisual.apply_to(spr, HeroVisual.resolve(heroes[i]))
		spr.position = Vector2(36, 66)
		holder.add_child(spr)
		_sprites.append(spr)
		var nm := UITheme.label(String(Game.HERO_NAMES[heroes[i]]).to_upper(), UITheme.GOLD)
		nm.position = Vector2(roundf((72 - UITheme.text_width(nm.text)) / 2.0), 74)
		holder.add_child(nm)
		var cl := UITheme.label("HUNFOLK HERO", UITheme.PAPER)
		cl.position = Vector2(roundf((72 - UITheme.text_width(cl.text)) / 2.0), 86)
		holder.add_child(cl)
	var help := UITheme.label("A / D CHOOSE   SPACE BEGIN" if not Game.wants_touch() else "TAP A HERO, TAP AGAIN TO BEGIN", UITheme.MUTED)
	help.position = Vector2(0, 200)
	help.size = Vector2(480, 10)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pick_root.add_child(help)
	var note := UITheme.label("NAMES ARE PLACEHOLDERS", Color(UITheme.MUTED, 0.6))
	note.position = Vector2(0, 214)
	note.size = Vector2(480, 10)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pick_root.add_child(note)
	_refresh()


func _on_card_input(ev: InputEvent, i: int) -> void:
	if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
		if _choice == i:
			_start()
		_choice = i
		_refresh()


func _refresh() -> void:
	for i in 2:
		var sel := i == _choice
		_cards[i].add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.INK, 0.9 if sel else 0.65), UITheme.LANTERN if sel else UITheme.EDGE, 1, 4))
		_cards[i].modulate = Color.WHITE if sel else Color(0.7, 0.7, 0.82)
		SheetLoader.play_dir(_sprites[i], ["walk"] if sel else ["idle"], "s")


func _start() -> void:
	if _phase != "pick":
		return
	_phase = "create"
	_pick_root.visible = false
	_tag.visible = false
	_create.begin("boy" if _choice == 0 else "girl")


func _on_created(h: String, r: String, c: String) -> void:
	if _phase != "create":
		return
	_phase = "go"
	Game.create_character(h, r, c)
	Game.goto_scene(Game.WORLD_SCENE)
