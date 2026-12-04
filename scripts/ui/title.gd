extends Control
## Title: choose Boy or Girl (left / right, tap a card), then Begin.
## Web test hooks: ?hero=girl&scene=world|battle skips the title.

var _choice := 0
var _cards: Array[PanelContainer] = []
var _sprites: Array[AnimatedSprite2D] = []
var _heroes := ["boy", "girl"]
var _t := 0.0


func _ready() -> void:
	theme = UITheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/backdrops/cloud-shrine-480.png")
	bg.position = Vector2.ZERO
	bg.size = Vector2(480, 270)
	bg.modulate = Color(0.55, 0.52, 0.78)
	add_child(bg)
	var title := Label.new()
	title.text = "POPPLE PETS"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("ffe9b0"))
	title.add_theme_constant_override("outline_size", 6)
	title.position = Vector2(0, 26)
	title.size = Vector2(480, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var sub := Label.new()
	sub.text = "Choose your hero"
	sub.position = Vector2(0, 60)
	sub.size = Vector2(480, 12)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)
	for i in 2:
		var card := PanelContainer.new()
		card.position = Vector2(162 + i * 86, 84)
		card.custom_minimum_size = Vector2(70, 96)
		card.size = Vector2(70, 96)
		card.gui_input.connect(_on_card_input.bind(i))
		add_child(card)
		_cards.append(card)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(62, 88)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(holder)
		var spr := AnimatedSprite2D.new()
		SheetLoader.apply_to(spr, Game.SHEETS[_heroes[i]])
		spr.position = Vector2(31, 72)
		SheetLoader.play_dir(spr, ["walk"], "s")
		holder.add_child(spr)
		_sprites.append(spr)
		var nm := Label.new()
		nm.text = "BOY  Swordsman" if i == 0 else "GIRL  Wizard"
		nm.add_theme_font_size_override("font_size", 6)
		nm.position = Vector2(0, 76)
		nm.size = Vector2(62, 10)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		holder.add_child(nm)
	var begin := Button.new()
	begin.text = "BEGIN"
	begin.position = Vector2(206, 194)
	begin.size = Vector2(68, 16)
	begin.pressed.connect(_start)
	begin.focus_mode = Control.FOCUS_NONE
	add_child(begin)
	var help := Label.new()
	help.text = "LEFT / RIGHT choose    ENTER begin"
	help.add_theme_font_size_override("font_size", 7)
	help.position = Vector2(0, 222)
	help.size = Vector2(480, 10)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.modulate = Color(1, 1, 1, 0.8)
	add_child(help)
	var foot := Label.new()
	foot.text = "Make Believe  ·  Godot " + Engine.get_version_info()["string"].get_slice(".", 0) + "." + Engine.get_version_info()["string"].get_slice(".", 1)
	foot.add_theme_font_size_override("font_size", 6)
	foot.position = Vector2(0, 256)
	foot.size = Vector2(476, 10)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.modulate = Color(1, 1, 1, 0.6)
	add_child(foot)
	_refresh()
	var h := Game.url_param("hero")
	if h == "girl":
		_choice = 1
	var sc := Game.url_param("scene")
	if sc == "world" or sc == "battle":
		Game.choose_hero(_heroes[_choice])
		get_tree().change_scene_to_file.call_deferred(Game.BATTLE_SCENE if sc == "battle" else Game.WORLD_SCENE)


func _on_card_input(ev: InputEvent, i: int) -> void:
	if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
		if _choice == i:
			_start()
		_choice = i
		_refresh()


func _refresh() -> void:
	for i in 2:
		var sel := i == _choice
		_cards[i].add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.INK, 0.85 if sel else 0.6), UITheme.LANTERN if sel else Color("5c5f9a"), 1, 4))
		_cards[i].modulate = Color(1, 1, 1, 1) if sel else Color(0.75, 0.75, 0.85, 1)
		SheetLoader.play_dir(_sprites[i], ["walk"] if sel else ["idle"], "s")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		_choice = 0
		_refresh()
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		_choice = 1
		_refresh()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"ui_accept"):
		_start()


func _start() -> void:
	set_process_unhandled_input(false)
	Game.choose_hero(_heroes[_choice])
	Game.goto_scene(Game.WORLD_SCENE)
