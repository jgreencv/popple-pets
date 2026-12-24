class_name HD2DNpc
extends Node3D
## A person in the HD-2D world drawn from a 30 px character sheet (the hero's layout): stands, turns to face you,
## walks to a point for a scene. Zeke (Captain Z as a boy) is the first.

const PS := 1.0 / 16.0

var id := ""
var display_name := ""
var sprite: PixelSprite3D
var facing := "s"
var label: Label3D
var _walk_to := Vector3.INF
var _walk_speed := 2.4
signal arrived


func setup(p_id: String, p_name: String, sheet: String, lean: float, face := "s") -> void:
	id = p_id
	display_name = p_name
	name = "Npc_%s" % p_id
	sprite = PixelSprite3D.from_sheet(sheet, HD2DSprites.texel(sheet), lean)  # one body scale with the hero
	add_child(sprite)
	facing = face
	sprite.play("idle", facing)
	label = Label3D.new()
	label.text = p_name
	label.font = HD2DUI.bold(true)  # the UI's fine bold type with its own ink outline, on the 960x540 grid
	label.font_size = 18
	label.pixel_size = PS * 0.5
	label.outline_size = 0
	label.modulate = HD2DUI.GOLD_HI
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.shaded = false
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0, 2.35, 0)
	label.visible = false
	add_child(label)


static func dir_of(v: Vector3) -> String:
	var a := atan2(v.x, v.z)  # 0 = +z (south, toward the camera)
	var deg := fposmod(rad_to_deg(a) + 22.5, 360.0)
	var dirs := ["s", "se", "e", "ne", "n", "nw", "w", "sw"]
	return dirs[int(deg / 45.0) % 8]


func face_toward(p: Vector3) -> void:
	var v := p - global_position
	v.y = 0.0
	if v.length() < 0.05:
		return
	facing = dir_of(v)
	sprite.play("idle", facing)


func walk_to(p: Vector3, speed := 2.4) -> void:
	_walk_to = p
	_walk_speed = speed


func _process(delta: float) -> void:
	if _walk_to == Vector3.INF:
		return
	var v := _walk_to - global_position
	v.y = 0.0
	if v.length() < 0.06:
		_walk_to = Vector3.INF
		sprite.play("idle", facing)
		arrived.emit()
		return
	facing = dir_of(v)
	sprite.play("walk", facing)
	global_position += v.normalized() * minf(v.length(), _walk_speed * delta)
