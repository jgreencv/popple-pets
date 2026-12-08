class_name PP3DKitHero
extends Node3D
## Drop-in for PP3DHero driving the rigged Suiren-kit hero (hero.glb + hero_anims.res).
## Same public API: set_move(speed01), play(action), is_busy(), flash(), action_finished, HEIGHT.
## Locomotion crossfades idle / walk / sprint (0.2 s) with playback speed matched to ground
## speed (the Meshy walk is a slow stroll, so the run clip carries normal 4.4 m/s movement and the
## walk only shows while easing in and out); actions are trimmed sections of the Meshy clips, sped up to the game's timing.

signal action_finished(action: String)

const HEIGHT := 1.55
const ANIMS := "res://three_d/models/kit/hero_anims.res"
const LOCO_BLEND := 0.2
## Ground speed (m/s) the in-place clips were authored at (feet planted at this speed).
const WALK_CLIP_SPEED := 0.9
const SPRINT_CLIP_SPEED := 4.6
## Game speeds that set_move() maps to (player3d: WALK 4.4 at 0.45, SPRINT 7.2 at 1.0).
const GAME_WALK := 4.4
const GAME_SPRINT := 7.2

## action: [clip, start, end, speed, blend_in, hold, cancel_after]
##   start/end are clip seconds; speed is playback rate; hold keeps the end pose until the next
##   play(); cancel_after (0..1 of the section) lets movement blend out of the recovery early.
const ACTIONS := {
	"attack": ["slash", 0.2, 1.25, 2.3, 0.07, false, 0.55],
	"attack2": ["slash", 0.42, 1.35, 2.1, 0.06, false, 0.55],
	"attack3": ["heavy", 0.55, 1.45, 1.9, 0.07, false, 0.7],
	"heavy": ["heavy", 0.3, 2.35, 1.9, 0.08, false, 0.75],
	"charge": ["parry", 0.0, 0.7, 1.4, 0.12, true, 2.0],
	"release": ["heavy", 0.55, 2.0, 2.1, 0.05, false, 0.7],
	"dodge": ["roll", 0.5, 1.85, 2.4, 0.06, false, 0.85],
	"jump": ["jump", 0.42, 1.4, 1.55, 0.06, false, 0.8],
	"hurt": ["hit", 0.0, 1.1, 1.8, 0.05, false, 0.5],
	"carve": ["pickup", 0.7, 2.7, 1.35, 0.15, false, 2.0],
	"contract": ["pickup", 0.7, 2.7, 1.35, 0.15, false, 2.0],
	# story poses (held): crouch from pickup, guard from parry
	"kneel": ["pickup", 0.9, 1.5, 1.0, 0.25, true, 2.0],
	"raise": ["parry", 0.0, 0.8, 1.0, 0.3, true, 2.0],
}

## The Meshy idle turns most of the way round at ~2.5 s; only its calm first stretch is used,
## ping-ponged so it loops without a pop.
const IDLE_CALM := 1.7

static var _lib: AnimationLibrary

var ap: AnimationPlayer
var skeleton: Skeleton3D
var body: Node3D  # PP3DKit.spawn root
var _mats: Array[BaseMaterial3D] = []
var _speed := 0.0
var _speed_s := 0.0
var _loco := ""
var _action := ""
var _act: Array = []
var _held := false
var _flash_tween: Tween
var _built := false


func _ready() -> void:
	if not _built:
		build()


func build() -> void:
	_built = true
	body = PP3DKit.spawn("hero")
	add_child(body)
	ap = body.find_children("*", "AnimationPlayer", true, false)[0]
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	ap.add_animation_library("kit", library())
	ap.playback_default_blend_time = 0.0
	_mats = PP3DKit.own_materials(body)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).extra_cull_margin = 1.5  # skinned AABB is in bind space
	ap.animation_finished.connect(_on_anim_finished)
	_set_loco("idle", 0.0)


## Shared AnimationLibrary: the retargeted clips with the jump's own hip lift flattened
## (the controller already moves the body up, so the clip only crouches and tucks) and the
## heavy's 0.7 m leap damped to a hop, so combo / charged strikes stay grounded.
static func library() -> AnimationLibrary:
	if _lib != null:
		return _lib
	var src: AnimationLibrary = load(ANIMS)
	_lib = AnimationLibrary.new()
	for n in src.get_animation_list():
		var a: Animation = src.get_animation(n)
		if n == "jump" or n == "heavy":
			var keep := 0.0 if n == "jump" else 0.3  # share of the lift above standing hips kept
			a = a.duplicate(true)
			for t in a.get_track_count():
				if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with(":Hips"):
					var y0: float = (a.track_get_key_value(t, 0) as Vector3).y
					for k in a.track_get_key_count(t):
						var v: Vector3 = a.track_get_key_value(t, k)
						var y := v.y if v.y <= y0 else y0 + (v.y - y0) * keep
						a.track_set_key_value(t, k, Vector3(v.x, y, v.z))
		if n == "idle":
			a = _trim(a, IDLE_CALM, Animation.LOOP_PINGPONG)
		_lib.add_animation(n, a)
	return _lib


## Copy of `src` cut to [0, length] with the given loop mode.
static func _trim(src: Animation, length: float, loop: Animation.LoopMode) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = loop
	for t in src.get_track_count():
		var nt := a.add_track(src.track_get_type(t))
		a.track_set_path(nt, src.track_get_path(t))
		for k in src.track_get_key_count(t):
			var time := src.track_get_key_time(t, k)
			if time <= length + 0.001:
				a.track_insert_key(nt, time, src.track_get_key_value(t, k))
	return a


## 0 = idle breathing, 0..1 = walk -> sprint (same scale as PP3DHero).
func set_move(speed01: float) -> void:
	_speed = clampf(speed01, 0.0, 1.0)


func is_busy() -> bool:
	return _action != ""


func _ground_speed(s01: float) -> float:
	if s01 <= 0.45:
		return GAME_WALK * s01 / 0.45
	return GAME_WALK + (GAME_SPRINT - GAME_WALK) * (s01 - 0.45) / 0.55


func _process(delta: float) -> void:
	if not _built:
		return
	_speed_s = lerpf(_speed_s, _speed, 1.0 - exp(-10.0 * delta))
	if _action != "":
		var pos := ap.current_animation_position if ap.is_playing() else float(_act[2])
		var end: float = _act[2]
		var start: float = _act[1]
		if _held:
			return
		if pos >= end - 0.001:
			if _act[5]:
				_held = true
				ap.speed_scale = 0.0
				return
			_finish(LOCO_BLEND)
			return
		var frac := (pos - start) / maxf(end - start, 0.01)
		if frac >= float(_act[6]) and _speed > 0.2:
			_finish(0.18)
		return
	_update_loco()


func _update_loco() -> void:
	var s := _speed_s
	var want := _loco
	# hysteresis so the state never flickers at a threshold
	if _speed < 0.02 and s < 0.06:
		want = "idle"
	elif _loco == "sprint":
		if s < 0.17:
			want = "walk"
	elif _speed >= 0.02:
		want = "sprint" if s > 0.24 else "walk"
	var gs := _ground_speed(maxf(s, 0.08))
	var rate := 1.0
	match want:
		"walk":
			rate = clampf(gs / WALK_CLIP_SPEED, 0.9, 2.4)
		"sprint":
			rate = clampf(gs / SPRINT_CLIP_SPEED, 0.85, 1.6)
	if want != _loco:
		_set_loco(want, LOCO_BLEND)
	ap.speed_scale = rate


func _set_loco(name: String, blend: float) -> void:
	_loco = name
	ap.speed_scale = 1.0
	ap.play("kit/" + name, blend)


## Actions: attack, attack2, attack3, heavy, charge, release, dodge, jump, hurt, carve, contract
## (+ story poses kneel, raise: held until the next play() or stand()).
func play(action: String) -> void:
	if not _built:
		build()
	if not ACTIONS.has(action):
		push_warning("PP3DKitHero: unknown action '%s'" % action)
		return
	if action == "hurt":
		flash()
	_act = ACTIONS[action]
	_action = action
	_held = false
	ap.speed_scale = 1.0
	var clip := "kit/" + str(_act[0])
	var length := ap.get_animation(clip).length
	var end_cut := minf(float(_act[2]) + 0.25, length)
	ap.play_section(clip, float(_act[1]), end_cut, float(_act[4]), float(_act[3]))


## Leave a held pose (or any action) and blend back to locomotion.
func stand(blend := 0.5) -> void:
	if _action != "":
		_finish(blend)


func _finish(blend: float) -> void:
	var a := _action
	_action = ""
	_held = false
	_loco = ""
	_update_loco_now(blend)
	action_finished.emit(a)


func _update_loco_now(blend: float) -> void:
	var name := "idle"
	if _speed >= 0.02:
		name = "sprint" if _speed_s > 0.24 else "walk"
	_set_loco(name, blend)


func _on_anim_finished(_n: StringName) -> void:
	# section end reached before _process saw it (e.g. very fast playback)
	if _action != "" and not _held:
		if _act[5]:
			_held = true
		else:
			_finish(LOCO_BLEND)


func flash() -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(set_flash, 1.0, 0.0, 0.28)


## Emission pulse 0..1 (story_test drives this directly for the contract glow).
func set_flash(v: float) -> void:
	PP3DKit.set_flash(_mats, v)


## Model-space point at the top of the head (for camera framing / bubbles).
func head_position() -> Vector3:
	var b := skeleton.find_bone("Head")
	if b < 0:
		return global_position + Vector3(0, HEIGHT - 0.1, 0) * scale.y
	return skeleton.global_transform * skeleton.get_bone_global_pose(b).origin + Vector3(0, 0.12 * scale.y, 0)
