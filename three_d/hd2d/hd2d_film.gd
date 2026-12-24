class_name HD2DFilm
extends CanvasLayer
## The finished anime scenes, played inside the game (Jerome, Dec 23 9:48 PM: "i would love to marry the footage into
## the gameplay soon"). Each film plays full screen at its story beat with its own sound, Esc or Enter skips it, and
## it fades to the first playable frame at the same place and time of day. Films live in res://assets/films/ as
## Theora .ogv (what Godot plays), cut from popple-pets/first-hour-2026-12-23/anime-clips/ at the splits on the
## story canvas's "In the game" board. Where a beat has a film, the older panel cutscene for it is switched off, kept.

signal finished

const FILMS := {
	## beat id: [file, what it is, where its source is cut, the colour it hands over through]
	## Cut points: first-hour-2026-12-23/film-hand-overs.md (story lane, Dec 23; not yet confirmed by Jerome).
	"after_school_1": ["res://assets/films/after_school_1.ogv", "After School, 0 to 9.08", "after school at Kaiolu Bay; then the snowball fight on your handheld", Color(0.92, 0.95, 1.0)],
	"after_school_2": ["res://assets/films/after_school_2.ogv", "After School, 9.08 to end", "the fight won; then login night", Color(0.06, 0.06, 0.1)],
	"pale_keep_arrive": ["res://assets/films/pale_keep_arrive.ogv", "The Pale Keep, 0:00 to 0:30", "you fall asleep at the desk; then you walk to Lyra", Color(1.0, 0.99, 0.95)],
	"wake_suiren": ["res://assets/films/wake_suiren.ogv", "You Finally Made It, 0 to 15.46", "Taiga wakes you; then walk Suiren with him", Color(1.0, 0.97, 0.9)],
	"dock_froggle": ["res://assets/films/dock_froggle.ogv", "You Finally Made It, 15.46 to 34.58", "on the dock a Froggle comes up; then you ask it", Color(1.0, 0.97, 0.9)],
	"froggle_yes": ["res://assets/films/froggle_yes.ogv", "You Finally Made It, 34.58 to end", "Froggle says yes; then the Lantern Map and your first fights", Color(1.0, 0.97, 0.9)],
	"zeke_camp": ["res://assets/films/zeke_camp.ogv", "At Zeke's Camp, 0 to 26.38", "the camp at dusk; then you train", Color(0.08, 0.07, 0.1)],
	"camp_trained": ["res://assets/films/camp_trained.ogv", "At Zeke's Camp, 26.38 to 29.38", "training done; then the trials", Color(1.0, 0.97, 0.9)],
	"ren_comes": ["res://assets/films/ren_comes.ogv", "At Zeke's Camp 29.38 to end, then Ren 0 to 35.29", "the violet light; the Binder; Ren; then you fight him", Color(0.04, 0.05, 0.1)],
	"ren_gone": ["res://assets/films/ren_gone.ogv", "Ren, 35.29 to end", "Ren's lantern cracks and he goes; back to the camp", Color(0.04, 0.05, 0.1)],
	"want_in": ["res://assets/films/want_in.ogv", "Want In, and the Fox Kit, whole", "Zeke's offer, then Suzu brings the Fox Kit in the morning", Color(1.0, 0.97, 0.9)],
}

var playing := false
var skippable := true
var auto := false              ## tests: end after a moment instead of the whole film
var hand_over := Color(1.0, 0.99, 0.95)  ## the colour this film fades out through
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
	hand_over = FILMS[id][3] if (FILMS[id] as Array).size() > 3 else Color(1.0, 0.99, 0.95)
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
	_black.color = hand_over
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
