class_name ZZekeModel
extends Node3D
## Zeke (JR) rigged model: z/models/zeke.glb + z/models/zeke_anims.res (Meshy clips retargeted by
## three_d/tools/build_hero_anims.gd). Faces +Z. Locomotion = crossfaded idle / walk / sprint with
## playback matched to ground speed; actions = trimmed sections of the attack / roll clips.

signal action_finished(action: String)
signal action_hit(action: String)

const GLB := "res://z/models/zeke.glb"
const ANIMS := "res://z/models/zeke_anims.res"
const LOCO_BLEND := 0.22
## ground speed (m/s) the in-place clips were authored at
const WALK_CLIP_SPEED := 1.25
const SPRINT_CLIP_SPEED := 5.2
## the Meshy idle turns sideways after ~1.6 s; only the calm start is used, ping-ponged
const IDLE_CALM := 1.5

## action: [clip, start, end, speed, blend_in, hit_at (0..1 of section), cancel_after (0..1)]
## Tuned against the clip sheet (z/tools/clip_sheet.tscn). Edit here to retime the combo.
static var ACTIONS := {
	"slash1": ["slash", 0.25, 1.3, 1.7, 0.07, 0.42, 0.62],
	"slash2": ["lslash", 0.35, 1.85, 2.2, 0.07, 0.55, 0.66],
	"slash3": ["thrust", 0.95, 2.45, 1.9, 0.07, 0.55, 0.72],
	"roll": ["roll", 0.2, 1.6, 1.6, 0.05, -1.0, 0.85],
}

static var _lib: AnimationLibrary
static var _doc: GLTFDocument
static var _state: GLTFState

var ap: AnimationPlayer
var skeleton: Skeleton3D
var _speed := 0.0
var _loco := ""
var _action := ""
var _act: Array = []
var _hit_sent := false
var _idle_dir := 1.0
var _mats: Array[BaseMaterial3D] = []


func _ready() -> void:
	if _state == null:
		_doc = GLTFDocument.new()
		_state = GLTFState.new()
		_doc.append_from_buffer(FileAccess.get_file_as_bytes(GLB), "", _state)
		_lib = load(ANIMS)
	var m := _doc.generate_scene(_state)
	add_child(m)
	for old in m.find_children("*", "AnimationPlayer", true, false):
		old.get_parent().remove_child(old)
		old.free()
	skeleton = m.find_children("*", "Skeleton3D", true, false)[0]
	ap = AnimationPlayer.new()
	m.add_child(ap)
	ap.add_animation_library("", _lib)
	ap.animation_finished.connect(_on_finished)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var mat := (mi as MeshInstance3D).get_active_material(i)
			if mat is BaseMaterial3D:
				var b: BaseMaterial3D = mat.duplicate()
				b.roughness = 0.85
				b.metallic = 0.0
				b.metallic_specular = 0.25
				b.rim_enabled = true
				b.rim = 0.25
				b.rim_tint = 0.6
				b.emission_enabled = true
				b.emission = Color.WHITE
				b.emission_energy_multiplier = 0.0
				(mi as MeshInstance3D).set_surface_override_material(i, b)
				_mats.append(b)
	_set_loco("idle", 0.0)


func bone_attach(bone: String) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	return ba


func is_busy() -> bool:
	return _action != ""


func can_cancel() -> bool:
	if _action == "":
		return true
	return _progress() >= float(_act[6])


func current_action() -> String:
	return _action


## speed in m/s on the ground
func set_move(speed: float) -> void:
	_speed = speed


func play(action: String) -> void:
	var a: Array = ACTIONS[action]
	_action = action
	_act = a
	_hit_sent = false
	ap.speed_scale = 1.0
	ap.play(a[0], a[4], a[3])
	ap.seek(a[1], true)


func flash(v: float) -> void:
	for b in _mats:
		b.emission_energy_multiplier = v * 0.5


func _progress() -> float:
	if _act.is_empty():
		return 1.0
	return clampf((ap.current_animation_position - float(_act[1])) / (float(_act[2]) - float(_act[1])), 0.0, 1.0)


func _set_loco(name: String, blend: float) -> void:
	if _loco == name and ap.current_animation == name:
		return
	_loco = name
	ap.play(name, blend)


func _process(_dt: float) -> void:
	if _action != "":
		var p := _progress()
		if not _hit_sent and float(_act[5]) >= 0.0 and p >= float(_act[5]):
			_hit_sent = true
			action_hit.emit(_action)
		if ap.current_animation_position >= float(_act[2]) or ap.current_animation != _act[0]:
			var done := _action
			_action = ""
			_act = []
			_loco = ""
			action_finished.emit(done)
		else:
			return
	var target := "idle"
	var rate := 1.0
	if _speed > 3.2:
		target = "sprint"
		rate = clampf(_speed / SPRINT_CLIP_SPEED, 0.7, 1.6)
	elif _speed > 0.15:
		target = "walk"
		rate = clampf(_speed / WALK_CLIP_SPEED, 0.6, 2.4)
	_set_loco(target, LOCO_BLEND)
	if target == "idle":
		var pos := ap.current_animation_position
		if pos >= IDLE_CALM:
			_idle_dir = -1.0
		elif pos <= 0.05:
			_idle_dir = 1.0
		rate = 0.8 * _idle_dir
	ap.speed_scale = rate


func _on_finished(_n: StringName) -> void:
	pass
