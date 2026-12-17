extends SceneTree
## Builds res://three_d/models/kit/hero_anims.res from the Meshy-rigged clip GLBs.
## Every Meshy clip comes with its own re-rig of the same mesh: the 24 joints share names
## but NOT their local axes (Head differs by ~1.7 rad between walk.glb and hero.glb), so raw
## tracks twist the hero. Each clip is therefore retargeted through the skin bind poses:
##   G_hero = G_clip * inverse(Bind_clip) * Bind_hero   (per joint, skeleton space)
## which makes the hero mesh deform exactly like the clip's mesh, then baked to local
## rotation tracks (+ Hips position) at 30 fps.
## Root motion: hips X/Z are pinned to the first key (the controller moves the body); Y is kept.
## Usage: godot --headless --path . --script res://three_d/tools/build_hero_anims.gd -- /tmp/kit/rig
## Optional: -- <src> <hero.glb res path> <out.res path> <key:loop,key:loop,...>  (used by Z World for Zeke)

const HERO := "res://three_d/models/kit/hero.glb"
const FPS := 30.0
const CLIPS := {
	"idle": ["idle", true], "walk": ["walk", true], "sprint": ["sprint", true],
	"jump": ["jump", false], "slash": ["slash", false], "heavy": ["heavy", false],
	"parry": ["parry", false], "hit": ["hit", false], "roll": ["roll", false], "pickup": ["pickup", false],
}


func _initialize() -> void:
	_run.call_deferred()


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := ERR_FILE_NOT_FOUND
	if path.begins_with("res://"):
		err = doc.append_from_buffer(FileAccess.get_file_as_bytes(path), "", st)
	else:
		err = doc.append_from_file(path, st)
	if err != OK:
		return null
	return doc.generate_scene(st)


## bone index -> bind global transform (skeleton space), from the first skinned mesh
static func _binds(scene: Node, sk: Skeleton3D) -> Dictionary:
	var out := {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var skin: Skin = (mi as MeshInstance3D).skin
		if skin == null:
			continue
		for i in skin.get_bind_count():
			var b := skin.get_bind_bone(i)
			if b < 0:
				b = sk.find_bone(skin.get_bind_name(i))
			if b >= 0 and not out.has(b):
				out[b] = skin.get_bind_pose(i).affine_inverse()
	return out


func _run() -> void:
	var src := "/tmp/kit/rig"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		src = args[0]
	var hero_path := HERO
	var out_path := "res://three_d/models/kit/hero_anims.res"
	var clips: Dictionary = CLIPS
	if args.size() > 3:
		hero_path = args[1]
		out_path = args[2]
		clips = {}
		for item in args[3].split(","):
			var kv := item.split(":")
			clips[kv[0]] = [kv[0], kv.size() > 1 and kv[1] == "1"]
	var hero := _load(hero_path)
	get_root().add_child(hero)
	var hsk: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	var hbind := _binds(hero, hsk)
	var lib := AnimationLibrary.new()
	for key in clips:
		var scene := _load(src.path_join(clips[key][0] + ".glb"))
		if scene == null:
			push_error("missing clip " + key)
			continue
		get_root().add_child(scene)
		var csk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
		var cbind := _binds(scene, csk)
		var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var an_name: StringName = ap.get_animation_list()[0]
		var src_anim := ap.get_animation(an_name)
		# per hero bone: matching clip bone + constant offset inverse(Bc) * Bh
		var map := {}
		for hb in hsk.get_bone_count():
			var cb := csk.find_bone(hsk.get_bone_name(hb))
			if cb >= 0 and hbind.has(hb) and cbind.has(cb):
				map[hb] = [cb, (cbind[cb] as Transform3D).affine_inverse() * (hbind[hb] as Transform3D)]
		var anim := Animation.new()
		anim.length = src_anim.length
		anim.loop_mode = Animation.LOOP_LINEAR if clips[key][1] else Animation.LOOP_NONE
		var tracks := {}
		var skel_path := str(hero.get_path_to(hsk))
		for hb in map:
			var t := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(t, NodePath(skel_path + ":" + hsk.get_bone_name(hb)))
			tracks[hb] = t
		var hips := hsk.find_bone("Hips")
		var hips_t := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(hips_t, NodePath(skel_path + ":Hips"))
		ap.play(an_name)
		var n := int(ceil(src_anim.length * FPS))
		var hips0 := Vector3.ZERO
		for f in n + 1:
			var time := minf(f / FPS, src_anim.length)
			ap.seek(time, true)
			var g := {}
			for hb in hsk.get_bone_count():
				if map.has(hb):
					g[hb] = csk.get_bone_global_pose(map[hb][0]) * (map[hb][1] as Transform3D)
			for hb in map:
				var par := hsk.get_bone_parent(hb)
				var pg: Transform3D = Transform3D.IDENTITY
				if par >= 0:
					pg = g[par] if g.has(par) else hsk.get_bone_global_rest(par)
				var local: Transform3D = pg.affine_inverse() * (g[hb] as Transform3D)
				anim.rotation_track_insert_key(tracks[hb], time, local.basis.get_rotation_quaternion())
				if hb == hips:
					if f == 0:
						hips0 = local.origin
					anim.position_track_insert_key(hips_t, time, Vector3(hips0.x, local.origin.y, hips0.z))
		lib.add_animation(key, anim)
		print(key, " len=", anim.length, " tracks=", anim.get_track_count(), " keys=", n + 1)
		scene.free()
	var err := ResourceSaver.save(lib, out_path)
	print("saved ", err)
	quit()
