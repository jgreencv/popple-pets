class_name LitShadow
extends Node2D
## v0.6 lighting: an actor's shadow (Lighting.add_shadow). Child of the actor, feet at its origin.
## - Stretches the actor's contact blob (Polygon2D) away from the strongest nearby lights (two blended so
##   it never pops; the mood's sun direction when no light is near).
## - MED+ also draws the sprite's current frame as a flat silhouette skewed along the same ground vector
##   (one extra quad, no light cost). Hidden in the legacy look (Lighting.set_enabled(false)).

const SIL_SHADER := "res://assets/shaders/lit_silhouette.gdshader"
const TINT := Color(0.102, 0.078, 0.188)
const UPDATE := 0.05

var sprite: CanvasItem
var blob: Polygon2D
var height := 40.0
var blob_size := Vector2(8, 3)

var _sv := Vector2.ZERO
var _target := Vector2.ZERO
var _alpha := 0.0
var _target_alpha := 0.0
var _t := 0.0
var _blob_poly := PackedVector2Array()
var _blob_xf := Transform2D.IDENTITY
var _blob_shaped := false
var _drawn_key := Vector4.ZERO
var _drawn_tex: Texture2D
var _ysign := -1.0
var _mat: ShaderMaterial


func _ready() -> void:
	name = "LitShadow"
	light_mask = 0
	_mat = ShaderMaterial.new()
	_mat.shader = load(SIL_SHADER)
	material = _mat
	if blob:
		_blob_poly = blob.polygon
		_blob_xf = blob.transform
	_refresh(true)


func _process(delta: float) -> void:
	_t += delta
	if _t >= UPDATE:
		_t = 0.0
		_refresh(false)
	var k := minf(1.0, delta * 10.0)
	_sv = _sv.lerp(_target, k)
	_alpha = lerpf(_alpha, _target_alpha, k)
	_apply()


func _refresh(snap: bool) -> void:
	var lit: bool = _lighting() != null and _lighting().is_enabled() and is_inside_tree()
	if not lit:
		_target = Vector2.ZERO
		_target_alpha = 0.0
	else:
		var r: Vector3 = _lighting()._shadow_for(global_position, height)
		_target = Vector2(r.x, r.y)
		_target_alpha = r.z
	if snap:
		_sv = _target
		_alpha = _target_alpha


func _lighting() -> Node:
	return get_node_or_null(^"/root/Lighting")


func _apply() -> void:
	var lighting := _lighting()
	var on: bool = lighting != null and lighting.is_enabled()
	# contact blob: egg-shaped stretch toward the shadow vector
	if blob and is_instance_valid(blob):
		if on and _sv.length() > 0.5:
			var u := _sv.normalized()
			var len := _sv.length()
			var poly := PackedVector2Array()
			poly.resize(_blob_poly.size())
			for i in _blob_poly.size():
				var p: Vector2 = _blob_poly[i]
				var pn := p / blob_size
				var push := maxf(0.0, pn.normalized().dot(u)) if pn.length() > 0.001 else 0.0
				poly[i] = p + u * (len * 0.45 * push) + _sv * 0.12
			blob.polygon = poly
			_blob_shaped = true
		elif _blob_shaped:
			blob.polygon = _blob_poly
			_blob_shaped = false
	# silhouette
	var show_sil: bool = on and lighting.shadows_enabled() and _sv.length() > 2.0 and sprite != null \
		and is_instance_valid(sprite) and sprite.visible
	visible = show_sil
	if not show_sil:
		return
	var tex := _frame_texture()
	var key := Vector4(roundf(_sv.x * 2.0), roundf(_sv.y * 2.0), roundf(_alpha * 50.0), _flip_state())
	if key != _drawn_key or tex != _drawn_tex:
		_drawn_key = key
		_drawn_tex = tex
		_mat.set_shader_parameter(&"tint", Color(TINT.r, TINT.g, TINT.b, _alpha))
		queue_redraw()


func _flip_state() -> float:
	var f := 0.0
	if sprite is AnimatedSprite2D:
		var a := sprite as AnimatedSprite2D
		f = (1.0 if a.flip_h else 0.0) + (2.0 if a.flip_v else 0.0)
		f += float(a.frame) * 4.0 + float(String(a.animation).hash() % 997) * 4096.0
	elif sprite is Sprite2D:
		f = 1.0 if (sprite as Sprite2D).flip_h else 0.0
	return f


func _frame_texture() -> Texture2D:
	if sprite is AnimatedSprite2D:
		var a := sprite as AnimatedSprite2D
		if a.sprite_frames and a.sprite_frames.has_animation(a.animation):
			return a.sprite_frames.get_frame_texture(a.animation, a.frame)
	elif sprite is Sprite2D:
		return (sprite as Sprite2D).texture
	return null


func _draw() -> void:
	var tex := _frame_texture()
	if tex == null or height <= 0.0:
		return
	# actor space: ground at y = 0, a pixel at height h lands at sv * h / height on the ground
	var yy := -_sv.y / height
	if absf(yy) < 0.22:
		_ysign = signf(yy) if absf(yy) > 0.02 else _ysign
		yy = 0.22 * _ysign
	else:
		_ysign = signf(yy)
	var skew := Transform2D(Vector2(1, 0), Vector2(-_sv.x / height, yy), Vector2.ZERO)
	var st := (sprite as Node2D).transform if sprite is Node2D else Transform2D.IDENTITY
	st.origin.y = 0.0  # bob / jump offsets stay on the sprite; the shadow stays on the ground
	draw_set_transform_matrix(skew * st)
	var s := tex.get_size()
	var ofs := Vector2.ZERO
	var flip_h := false
	var flip_v := false
	if sprite is AnimatedSprite2D:
		var a := sprite as AnimatedSprite2D
		ofs = a.offset - (s / 2.0 if a.centered else Vector2.ZERO)
		flip_h = a.flip_h
		flip_v = a.flip_v
	elif sprite is Sprite2D:
		var sp := sprite as Sprite2D
		ofs = sp.offset - (s / 2.0 if sp.centered else Vector2.ZERO)
		flip_h = sp.flip_h
		flip_v = sp.flip_v
	var size := Vector2(-s.x if flip_h else s.x, -s.y if flip_v else s.y)
	draw_texture_rect(tex, Rect2(ofs, size), false)
