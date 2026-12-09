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
const RUN_CLIP_SPEED := 5.0
const SPRINT_CLIP_SPEED := 7.2
## the Lane A idle is calm throughout; ping-pong within it
const IDLE_CALM := 3.9

## action: [clip, start, end, speed, blend_in, hit_at (0..1 of section), cancel_after (0..1)]
## Lane A rig (Dec 9). Twin blades = t1..t4, greatsword = g1..g3, clamp = the merge/split beat.
## Tuned against the raw clip sheets (z/tools/raw_sheet.tscn). Edit here to retime.
static var ACTIONS := {
	"t1": ["tcombo2", 0.15, 1.35, 1.6, 0.06, 0.45, 0.6],
	"t2": ["tcombo2", 1.3, 2.7, 1.7, 0.06, 0.35, 0.62],
	"t3": ["tcombo3", 1.25, 2.9, 1.7, 0.06, 0.38, 0.66],
	"t4": ["tspin", 0.55, 3.4, 1.65, 0.07, 0.42, 0.8],
	"g1": ["gcharge", 0.2, 2.0, 1.35, 0.08, 0.48, 0.7],
	"g2": ["gspin", 0.25, 2.2, 1.3, 0.08, 0.45, 0.7],
	"g3": ["ghammer", 0.35, 1.85, 1.15, 0.08, 0.62, 0.8],
	"clamp": ["judgment", 2.3, 4.0, 1.5, 0.1, 0.45, 0.9],
	"roll": ["roll", 0.0, 1.45, 1.45, 0.05, -1.0, 0.85],
}
## multi-hit actions: extra hit marks (0..1) after the first
static var EXTRA_HITS := {"t4": [0.6, 0.78], "g2": [0.68]}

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
var _mats: Array[ShaderMaterial] = []
var combat := false
var _hits_sent := 0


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
	_mats = ZAssets.toonify(m, true, 1.7, 0.4)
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
	_hits_sent = 0
	ap.speed_scale = 1.0
	ap.play(a[0], a[4], a[3])
	ap.seek(a[1], true)


func flash(v: float) -> void:
	for b in _mats:
		b.set_shader_parameter("flash", v * 0.35)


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
		var extra: Array = EXTRA_HITS.get(_action, [])
		if _hit_sent and _hits_sent < extra.size() and p >= float(extra[_hits_sent]):
			_hits_sent += 1
			action_hit.emit(_action)
		if ap.current_animation_position >= float(_act[2]) or ap.current_animation != _act[0]:
			var done := _action
			_action = ""
			_act = []
			_loco = ""
			action_finished.emit(done)
		else:
			return
	var target := "stance" if combat else "idle"
	var rate := 1.0
	if _speed > 6.0:
		target = "sprint"
		rate = clampf(_speed / SPRINT_CLIP_SPEED, 0.75, 1.4)
	elif _speed > 2.2:
		target = "run"
		rate = clampf(_speed / RUN_CLIP_SPEED, 0.7, 1.4)
	elif _speed > 0.15:
		target = "walk"
		rate = clampf(_speed / WALK_CLIP_SPEED, 0.6, 2.0)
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
