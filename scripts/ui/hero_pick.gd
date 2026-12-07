class_name HeroPick
extends Control
## v0.5: the hero pick (boy or girl), moved out of the old intro so the Pale Keep can host it.
## One tap selects a card; the BEGIN button (or Space / Enter / pad A) goes on. No second tap or double-tap
## is ever needed (Jerome got stuck on a double-tap screen). A / D (or left / right) move the selection.

signal picked(hero: String)

const HEROES := ["boy", "girl"]

var choice := 0
var heading := "WHO LOOKS BACK FROM THE WATER?"
var _cards: Array[PanelContainer] = []
var _sprites: Array[AnimatedSprite2D] = []
var _h: Label
var _help: Label
var _begin: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_h = UITheme.label(heading, UITheme.GOLD, 2)
	_h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_h)
	for i in 2:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(80, 112)
		card.gui_input.connect(_on_card_input.bind(i))
		add_child(card)
		_cards.append(card)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(72, 104)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(holder)
		var spr := AnimatedSprite2D.new()
		HeroVisual.apply_to(spr, HeroVisual.resolve(HEROES[i]))
		spr.position = Vector2(36, 66)
		holder.add_child(spr)
		_sprites.append(spr)
		var nm := UITheme.label(String(Game.HERO_NAMES[HEROES[i]]), UITheme.GOLD)
		nm.position = Vector2(roundf((72 - UITheme.text_width(nm.text)) / 2.0), 74)
		holder.add_child(nm)
		var cl := UITheme.label("BOY" if i == 0 else "GIRL", UITheme.PAPER)
		cl.position = Vector2(roundf((72 - UITheme.text_width(cl.text)) / 2.0), 86)
		holder.add_child(cl)
	_help = UITheme.label("", UITheme.PAPER)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_help)
	_begin = Button.new()
	_begin.text = "BEGIN >"
	_begin.focus_mode = Control.FOCUS_NONE
	_begin.custom_minimum_size = Vector2(96, 26)
	_begin.pressed.connect(confirm)
	add_child(_begin)
	Layout.changed.connect(func(_m: String) -> void: layout())
	Layout.touch_changed.connect(func(_on: bool) -> void: layout())
	layout()
	refresh()


func layout() -> void:
	var vs := Layout.size()
	var port := Layout.is_portrait()
	_h.text = heading
	_h.size = Vector2(vs.x - 20, 40 if port else 20)
	_h.position = Vector2(10, roundf(vs.y * (0.16 if port else 0.13)))
	var top := roundf(vs.y * (0.3 if port else 0.27))
	for i in _cards.size():
		_cards[i].position = Vector2(roundf(vs.x / 2.0 - 90 + i * 100), top)
	var below := top + 122
	_help.text = "TAP A HERO, THEN BEGIN" if Game.wants_touch() else "A / D CHOOSE   SPACE BEGIN"
	_help.size = Vector2(vs.x, 10)
	_help.position = Vector2(0, below)
	_begin.position = Vector2(roundf(vs.x / 2.0 - 48), below + 16)
	queue_redraw()


## A soft dark veil and a band behind the heading, so gold text reads over the white Keep too.
func _draw() -> void:
	var vs := Layout.size()
	draw_rect(Rect2(Vector2.ZERO, vs), Color(UITheme.INK, 0.28))
	var hb := Rect2(0, _h.position.y - 6, vs.x, _h.size.y + 10)
	draw_rect(hb, Color(UITheme.INK, 0.78))
	var lb := Rect2(0, _help.position.y - 4, vs.x, 18)
	draw_rect(lb, Color(UITheme.INK, 0.7))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		choice = 0
		refresh()
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		choice = 1
		refresh()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"attack") or event.is_action_pressed(&"ui_accept"):
		confirm()
	else:
		return
	get_viewport().set_input_as_handled()


## Touch arrives as an emulated mouse press, so reading mouse only means one tap = one event.
func _on_card_input(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		choice = i
		refresh()
		accept_event()


func refresh() -> void:
	for i in _cards.size():
		var sel := i == choice
		_cards[i].add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.INK, 0.92 if sel else 0.7), UITheme.LANTERN if sel else UITheme.EDGE, 1, 4))
		_cards[i].modulate = Color.WHITE if sel else Color(0.75, 0.75, 0.86)
		SheetLoader.play_dir(_sprites[i], ["walk"] if sel else ["idle"], "s")


func confirm() -> void:
	if visible:
		picked.emit(HEROES[choice])
