class_name AnimeBust
extends Control
## One speaker's anime bust beside the dialogue box: slides in, flaps its mouth while the line types (on twos,
## about 8 drawings a second), blinks now and then, and holds an expression drawing for strong moods.

const FLAP := 0.125   ## seconds per mouth drawing (anime "on twos" at 16 fps)
const SLIDE := 0.18

var key := ""
var mood := "neutral"
var talking := false
var _tex: TextureRect
var _t := 0.0
var _blink_in := 2.5
var _blink_left := 0.0
var _mouth := 0
var _tw: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex = TextureRect.new()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_tex)
	visible = false


## Show `who`'s bust in `m` (a mood from AnimeCast.MOODS). Slides in when the speaker changes.
func show_speaker(k: String, m := "neutral") -> void:
	var changed := k != key or not visible
	key = k
	mood = m if m in AnimeCast.MOODS else "neutral"
	_mouth = 0
	_refresh()
	if changed:
		visible = true
		if _tw:
			_tw.kill()
		_tex.position.x = -24.0
		modulate.a = 0.0
		_tw = create_tween().set_parallel(true)
		_tw.tween_property(self, "modulate:a", 1.0, SLIDE)
		_tw.tween_property(_tex, "position:x", 0.0, SLIDE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func hide_bust() -> void:
	if not visible:
		return
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, SLIDE * 0.8)
	_tw.tween_callback(func() -> void:
		visible = false
		key = "")


func _flaps() -> bool:
	return mood == "neutral" or mood == "smile"


func _refresh() -> void:
	if key == "":
		return
	var f := mood
	if _flaps():
		var p := "s_" if mood == "smile" else "m_"
		if _blink_left > 0.0 and not talking:
			f = p + "blink"
		else:
			f = p + ["closed", "half", "open", "half"][_mouth] if talking else p + "closed"
	var t := AnimeCast.frame(key, f)
	if t == null:
		t = AnimeCast.frame(key, "m_closed")
	_tex.texture = t


func _process(delta: float) -> void:
	if not visible or key == "":
		return
	_t += delta
	var dirty := false
	if talking and _flaps() and _t >= FLAP:
		_t = 0.0
		_mouth = (_mouth + 1) % 4
		dirty = true
	elif not talking and _mouth != 0:
		_mouth = 0
		dirty = true
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink_left = 0.14
		_blink_in = randf_range(2.2, 4.6)
		dirty = true
	if _blink_left > 0.0:
		_blink_left -= delta
		if _blink_left <= 0.0:
			dirty = true
	if dirty:
		_refresh()
