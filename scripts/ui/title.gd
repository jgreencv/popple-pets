extends Control
## Title: Continue (when a save exists) / New Game. New Game plays the intro, which ends with the hero pick.
## Web test hooks: ?hero=girl&scene=world|battle skips the title (fresh run); ?continue=1 loads the save.

var _items: Array[Dictionary] = []
var _sel := 0
var _t := 0.0
var _menu: Control
var _busy := false


func _ready() -> void:
	theme = UITheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Game.current_scene = Game.TITLE_SCENE
	var bg := TextureRect.new()
	bg.texture = load("res://assets/backdrops/cloud-shrine-480.png")
	bg.size = Vector2(480, 270)
	bg.modulate = Color(0.55, 0.52, 0.78)
	add_child(bg)
	var title := UITheme.label("POPPLE PETS", UITheme.GOLD, 3)
	title.position = Vector2(0, 40)
	title.size = Vector2(480, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var sub := UITheme.label("A TAMER'S TALE OF SUIREN", UITheme.PAPER)
	sub.position = Vector2(0, 74)
	sub.size = Vector2(480, 10)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(sub)
	for i in 2:
		var spr := AnimatedSprite2D.new()
		HeroVisual.apply_to(spr, HeroVisual.resolve("boy" if i == 0 else "girl"))
		SheetLoader.play_dir(spr, ["idle"], "se" if i == 0 else "sw")
		spr.position = Vector2(150 if i == 0 else 330, 170)
		add_child(spr)
	if Game.has_save():
		_items.append({"id": "continue", "text": "CONTINUE"})
	_items.append({"id": "new", "text": "NEW GAME"})
	_menu = Control.new()
	_menu.position = Vector2(180, 118)
	_menu.size = Vector2(120, _items.size() * 20)
	_menu.draw.connect(_draw_menu)
	_menu.gui_input.connect(_on_menu_input)
	add_child(_menu)
	var info := ""
	if Game.has_save():
		info = _save_summary()
	var si := UITheme.label(info, UITheme.MUTED)
	si.position = Vector2(0, 166)
	si.size = Vector2(480, 10)
	si.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(si)
	var help := UITheme.label("W/S CHOOSE   SPACE / ENTER SELECT" if not Game.wants_touch() else "TAP TO SELECT", UITheme.MUTED)
	help.position = Vector2(0, 236)
	help.size = Vector2(480, 10)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(help)
	var foot := UITheme.label("MAKE BELIEVE  V0.3", UITheme.MUTED)
	foot.position = Vector2(4, 258)
	foot.modulate.a = 0.7
	add_child(foot)
	# web / test hooks
	var sc := Game.url_param("scene")
	if Game.url_param("continue") == "1" and Game.has_save():
		_pick("continue")
	elif sc == "world" or sc == "battle" or sc == "entrance":
		Game.choose_hero("girl" if Game.url_param("hero") == "girl" else "boy")
		var path := Game.WORLD_SCENE
		if sc == "battle":
			path = Game.BATTLE_SCENE
		elif sc == "entrance":
			path = Game.ENTRANCE_SCENE
		get_tree().change_scene_to_file.call_deferred(path)


func _save_summary() -> String:
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.READ)
	if f == null:
		return ""
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return ""
	var mins := int(float(d.get("play_time", 0.0)) / 60.0)
	return "%s  LV %d   %d POPPLES   %dH %02dM" % [String(Game.HERO_NAMES.get(d.get("hero", "boy"), "")).to_upper(), int(d.get("hero_level", 5)),
		(d.get("party", []) as Array).size(), mins / 60, mins % 60]


func _process(delta: float) -> void:
	_t += delta
	_menu.queue_redraw()


func _draw_menu() -> void:
	var f := UITheme.font()
	for i in _items.size():
		var r := Rect2(0, i * 20, 120, 17)
		var on := i == _sel
		_menu.draw_rect(r, Color("3a3270", 0.95) if on else Color(UITheme.INK, 0.75))
		_menu.draw_rect(r, UITheme.GOLD if on else UITheme.EDGE, false, 1.0)
		var tx: String = _items[i]["text"]
		_menu.draw_string(f, Vector2((120 - UITheme.text_width(tx)) / 2.0, i * 20 + 12), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, UITheme.GOLD if on else UITheme.PAPER)
		if on:
			var bob := roundf(sin(_t * 6.0))
			_menu.draw_rect(Rect2(6 + bob, i * 20 + 6, 3, 5), UITheme.GOLD)


func _on_menu_input(ev: InputEvent) -> void:
	var pressed: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed)
	if not pressed:
		return
	var i := int(ev.position.y / 20)
	if i >= 0 and i < _items.size():
		_sel = i
		_pick(_items[i]["id"])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		_sel = (_sel - 1 + _items.size()) % _items.size()
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		_sel = (_sel + 1) % _items.size()
	elif event.is_action_pressed(&"confirm") or event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"attack"):
		_pick(_items[_sel]["id"])


func _pick(id: String) -> void:
	if _busy:
		return
	_busy = true
	if id == "continue":
		if not Game.load_game():
			_busy = false
			return
	else:
		Game.new_game()
