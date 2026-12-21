class_name HD2DTalk
extends CanvasLayer
## A dialogue box on the 480x270 UI grid in the shared HD2DUI look: a framed navy panel with a gold hairline, a name
## tab on its top edge in the speaker's colour (none for narration), an optional portrait well on the left, the line
## typing out in the fine pixel font, and a bobbing gold arrow once it has. Slides and fades in and out.
## Waits for Space or Enter (or moves on by itself in films and tests). `say` takes [[speaker, line], ...] and
## finishes with `done`. `portraits` maps a speaker to a Texture2D (48 x 48, shown with hard pixels).
## Dec 21: speakers with an anime set (AnimeCast) get their talking bust standing on the box's right end instead of
## the pixel well; its mouth moves while the line types. A line's optional third field is the bust's mood.

signal done
signal line_shown(speaker: String, text: String)

const W := 352.0
const H := 48.0
const PORTRAIT := 48.0
const PAD := 12.0
const ANIM := 0.15

var busy := false
var auto := false        ## move on by itself (films, tests)
var spoken: Array = []   ## every line shown: [speaker, text]
var portraits := {}      ## speaker -> Texture2D
var busts := true        ## anime talking busts for speakers that have a set
var hero_girl := false   ## "You" lines use the girl hero's default bust
const BUST := 112.0
var _bust: AnimeBust
var bust_keys: Array = []  ## every bust shown, in order (tests and films)
var _root: Control
var _box: Control
var _tab: Control
var _name: Label
var _text: Label
var _well: Control
var _face: TextureRect
var _arrow: Control
var _advance := false
var _tw: Tween
var _shown := false
var _bob := 0.0
var _speaker := ""


func _ready() -> void:
	layer = 8
	_root = Control.new()
	_root.name = "TalkBox"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.size = Vector2(W, H)
	_root.visible = false
	add_child(_root)
	_box = Control.new()
	_box.size = Vector2(W, H)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.draw.connect(func() -> void: HD2DUI.frame(_box, Rect2(Vector2.ZERO, _box.size)))
	_root.add_child(_box)
	_well = Control.new()
	_well.position = Vector2(5, H - PORTRAIT - 2.0 - 4.0)  # the bust rises a little above the box's top edge
	_well.size = Vector2(PORTRAIT + 2.0, PORTRAIT + 2.0)
	_well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_well.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, _well.size)
		HD2DUI.frame(_well, r, HD2DUI.GOLD, 1.0, true, Color("3a3f7a"), Color("4a2f52")))
	_root.add_child(_well)
	_face = TextureRect.new()
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_SCALE
	_face.position = Vector2(1, 1)
	_face.size = Vector2(PORTRAIT, PORTRAIT)
	_well.add_child(_face)
	_text = HD2DUI.label("", HD2DUI.CREAM)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(_text)
	_tab = Control.new()
	_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.draw.connect(_draw_tab)
	_root.add_child(_tab)
	_name = HD2DUI.label("", HD2DUI.GOLD_HI, true)
	_tab.add_child(_name)
	_arrow = Control.new()
	_arrow.size = Vector2(6, 4)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	_arrow.visible = false
	_root.add_child(_arrow)
	_bust = AnimeBust.new()
	_bust.size = Vector2(BUST, BUST)
	add_child(_bust)
	move_child(_bust, 0)  # behind the box, so the box's top edge crosses the bust's chest


func _draw_tab() -> void:
	var r := Rect2(Vector2.ZERO, _tab.size)
	var c := HD2DUI.speaker_color(_speaker)
	HD2DUI.frame(_tab, r, HD2DUI.GOLD, 1.0, false, HD2DUI.PANEL_TOP.lightened(0.08), HD2DUI.PANEL_TOP)
	_tab.draw_rect(Rect2(2.5, 1.0, r.size.x - 5.0, HD2DUI.DOT), Color(c, 0.9))  # the speaker's colour along the top
	_tab.draw_rect(Rect2(4.5, r.size.y / 2.0 - 1.0, 1.5, 1.5), c)  # a small gem before the name


## A small down-pointing gold chevron, one 960 pixel row at a time, with an ink shadow under it.
func _draw_arrow() -> void:
	var d := HD2DUI.DOT
	for i in 6:
		var w := 6.0 - float(i)
		var x := float(i) * d
		_arrow.draw_rect(Rect2(x, i * d + 1.0, w, d), Color(0, 0, 0, 0.5))
	for i in 6:
		var w := 6.0 - float(i)
		var x := float(i) * d
		_arrow.draw_rect(Rect2(x, i * d, w, d), HD2DUI.GOLD_HI if i < 3 else HD2DUI.GOLD)


func _process(delta: float) -> void:
	if _arrow.visible:
		_bob += delta
		_arrow.position.y = H - 8.0 + roundf((sin(_bob * 5.0) * 0.5 + 0.5) * 2.0) * HD2DUI.DOT


func _layout(who: String, bust := false) -> void:
	var has_face := not bust and portraits.has(who) and portraits[who] is Texture2D
	_well.visible = has_face
	if has_face:
		_face.texture = portraits[who]
	var tx := (PORTRAIT + 2.0 + 5.0 + 9.0) if has_face else PAD
	_text.position = Vector2(tx, 9.0)
	_text.custom_minimum_size = Vector2(W - tx - PAD - 6.0, 0)
	_text.size = Vector2(W - tx - PAD - 6.0, 0)
	_speaker = who
	_tab.visible = who != ""
	if who != "":
		_name.text = who
		_name.add_theme_color_override(&"font_color", HD2DUI.speaker_color(who).lerp(HD2DUI.CREAM, 0.25))
		var tw := HD2DUI.bold().get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, HD2DUI.FONT_SIZE).x
		_tab.size = Vector2(ceilf(tw) + 17.0, 14.0)
		_tab.position = Vector2(tx - 4.0 if has_face else 8.0, -8.0)
		_name.position = Vector2(8.5, 1.5)
		_tab.queue_redraw()
	_arrow.position = Vector2(W - 13.0, H - 8.0)


func _place() -> void:
	var vs := get_viewport().get_visible_rect().size
	_root.position = Vector2(roundf((vs.x - W) / 2.0), vs.y - H - 6.0)
	_bust.position = Vector2(_root.position.x + W - BUST + 6.0, _root.position.y - BUST + 16.0)


func _open() -> void:
	_place()
	if _tw:
		_tw.kill()
	var y := _root.position.y
	_root.visible = true
	if not _shown:
		_root.modulate.a = 0.0
		_root.position.y = y + 6.0
	_shown = true
	_tw = _root.create_tween().set_parallel(true)
	_tw.tween_property(_root, "modulate:a", 1.0, ANIM)
	_tw.tween_property(_root, "position:y", y, ANIM).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _close() -> void:
	_shown = false
	_bust.hide_bust()
	_arrow.visible = false
	if _tw:
		_tw.kill()
	_tw = _root.create_tween().set_parallel(true)
	_tw.tween_property(_root, "modulate:a", 0.0, ANIM * 0.8)
	_tw.tween_property(_root, "position:y", _root.position.y + 4.0, ANIM * 0.8).set_ease(Tween.EASE_IN)
	_tw.chain().tween_callback(func() -> void:
		if not _shown:
			_root.visible = false)


func say(lines: Array) -> void:
	busy = true
	_open()
	for ln: Array in lines:
		var who := String(ln[0])
		var txt := String(ln[1])
		spoken.append([who, txt])
		line_shown.emit(who, txt)
		var key := AnimeCast.key_for(who, hero_girl) if busts else ""
		var has_bust := AnimeCast.has_set(key)
		if has_bust:
			_bust.show_speaker(key, String(ln[2]) if ln.size() > 2 else "neutral")
			bust_keys.append(key)
			_bust.talking = true
		else:
			_bust.hide_bust()
		_layout(who, has_bust)
		_text.text = txt
		_text.visible_ratio = 0.0
		_arrow.visible = false
		await get_tree().process_frame
		if OS.is_debug_build() and spoken.size() == 2:
			print("HD2D talk box ", _box.size, " text ", _text.size, " in ", get_viewport().get_visible_rect().size)
		var type_t := clampf(txt.length() * 0.028, 0.35, 2.2)
		var tw := create_tween()
		tw.tween_property(_text, "visible_ratio", 1.0, type_t)
		await tw.finished
		_bust.talking = false
		_bob = 0.0
		_arrow.visible = true
		_advance = false
		var wait := 0.0
		var need := 1.1 + txt.length() * 0.035
		while not _advance and not (auto and wait >= need):
			await get_tree().process_frame
			wait += get_process_delta_time()
	_close()
	busy = false
	done.emit()


## Move on to the next line once this one has typed out (as Space does).
func advance() -> void:
	if busy and _text.visible_ratio >= 1.0:
		_advance = true


func _unhandled_input(e: InputEvent) -> void:
	if not busy:
		return
	if e.is_action_pressed(&"hd2d_jump") or e.is_action_pressed(&"ui_accept"):
		if _text.visible_ratio < 1.0:
			return
		_advance = true
		get_viewport().set_input_as_handled()
