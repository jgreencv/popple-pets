class_name HD2DStart
extends Control
## HD-2D start menu: Continue (your saved tamer), New character (the creator), Open world (straight into Suiren,
## as your saved tamer if there is one), Story mode (comes next, Phase B). Keys, pad or mouse.

const SLICE_SCENE := "res://three_d/hd2d/hd2d_slice.tscn"
const CREATOR_SCENE := "res://three_d/hd2d/hd2d_creator.tscn"
const AWAKEN_SCENE := "res://three_d/hd2d/hd2d_awaken.tscn"  ## the Essence scene and your name, before the creator (PP-S73)

var buttons: Array[Button] = []
var _confirm_new := false
var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := String(a).trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("0c0f22")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 26:  # a sky of small Essence stars drifting up
		var s := TextureRect.new()
		s.texture = HD2DLight.star_texture()
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.position = Vector2(r.randf_range(0, 480), r.randf_range(0, 270))
		s.modulate = Color(1, 1, 1, r.randf_range(0.25, 0.8))
		add_child(s)
		var tw := s.create_tween().set_loops()
		var dur := r.randf_range(5.0, 11.0)
		tw.tween_property(s, "position:y", s.position.y - 60.0, dur)
		tw.tween_property(s, "position:y", s.position.y, 0.0)
	var title := Label.new()
	title.text = "Popple Pets"
	title.add_theme_color_override(&"font_color", Color("ffe39e"))
	title.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.7))
	title.scale = Vector2(3, 3)
	title.position = Vector2(150, 40)
	add_child(title)
	var sub := Label.new()
	sub.text = "Suiren, in light"
	sub.add_theme_color_override(&"font_color", Color(0.7, 0.82, 1.0))
	sub.position = Vector2(196, 86)
	add_child(sub)
	var has_save := HD2DSave.exists()
	var items := []
	if has_save:
		items.append(["Continue: %s" % HD2DSave.summary(), _continue, true])
	items.append(["New game", _new, true])  # the first-hour story run (Dec 23): creator, home, Pale Keep, Suiren
	items.append(["Open world", _open, true])
	for i in items.size():
		var b := Button.new()
		b.text = String(items[i][0])
		b.position = Vector2(150, 120 + i * 24)
		b.custom_minimum_size = Vector2(180, 20)
		b.disabled = not bool(items[i][2])
		b.pressed.connect(items[i][1])
		add_child(b)
		buttons.append(b)
	buttons[0].grab_focus()
	if String(_args.get("film", "")) == "creator":
		_film.call_deferred()


func _continue() -> void:
	HD2DSave.boot = {"mode": "continue"}
	get_tree().change_scene_to_file(SLICE_SCENE)


func _open() -> void:
	HD2DSave.boot = {"mode": "continue"}  # your saved tamer if there is one, else the default look
	get_tree().change_scene_to_file(SLICE_SCENE)


func _new() -> void:
	if HD2DSave.exists() and not _confirm_new:
		_confirm_new = true
		for b in buttons:
			if b.text == "New game":
				b.text = "New game: replaces your save. Again?"
		return
	HD2DSave.pending_name = ""
	get_tree().change_scene_to_file(AWAKEN_SCENE)


func _film() -> void:
	await get_tree().create_timer(2.2).timeout
	HD2DSave.erase()
	get_tree().change_scene_to_file(CREATOR_SCENE)
