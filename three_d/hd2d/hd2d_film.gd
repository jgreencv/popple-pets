class_name HD2DFilm
extends CanvasLayer
## The finished anime scenes, played inside the game (Jerome, Dec 23 9:48 PM: "i would love to marry the footage into
## the gameplay soon"). Each film plays full screen at its story beat with its own sound, Esc or Enter skips it, and
## it fades to the first playable frame at the same place and time of day. Films live in res://assets/films/ as
## Theora .ogv (what Godot plays), cut from popple-pets/first-hour-2026-12-23/anime-clips/ at the splits on the
## story canvas's "In the game" board. Where a beat has a film, the older panel cutscene for it is switched off, kept.

signal finished

const FILMS := {
	## beat id: [file, what it is, where its source is cut]
	"pale_keep_arrive": ["res://assets/films/pale_keep_arrive.ogv", "The Pale Keep, 0:00 to 0:30", "you fall asleep at the desk; then you walk to Lyra"],
}

var playing := false
var skippable := true
var auto := false              ## tests: end after a moment instead of the whole film
var _video: VideoStreamPlayer
var _black: ColorRect
var _hint: Label


func _ready() -> void:
	layer = 60
	visible = false


static func has_film(id: String) -> bool:
	return FILMS.has(id) and ResourceLoader.exists(String(FILMS[id][0]))


func play(id: String) -> void:
	if not has_film(id):
		return
	var stream := load(String(FILMS[id][0])) as VideoStream
	if stream == null:
		return
	for c in get_children():
		c.queue_free()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 1)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_black)
	_video = VideoStreamPlayer.new()
	_video.stream = stream
	_video.expand = true
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_video)
	_hint = Label.new()
	_hint.text = "Esc to skip"
	_hint.add_theme_font_override(&"font", HD2DUI.font(true))
	_hint.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.55))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
	root.add_child(_hint)
	visible = true
	playing = true
	_video.finished.connect(_end)
	_video.play()
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if is_instance_valid(_hint):
			_hint.visible = false)
	if auto:
		get_tree().create_timer(1.5).timeout.connect(_end)
	await finished


func _end() -> void:
	if not playing:
		return
	playing = false
	if _video:
		_video.stop()
	# the film fades to a soft white, the colour the Keep fades in from, so no other place shows in between
	_black.color = Color(1.0, 0.99, 0.95, 1.0)
	var tw := create_tween()
	tw.tween_property(_video, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func() -> void: finished.emit())


## Take the film's last white away once the game has its own cover up.
func close() -> void:
	visible = false
	for c in get_children():
		c.queue_free()


func _unhandled_input(e: InputEvent) -> void:
	if not playing or not skippable:
		return
	if e.is_action_pressed(&"ui_cancel") or e.is_action_pressed(&"ui_accept"):
		_end()
		get_viewport().set_input_as_handled()
