class_name PixelSprite3D
extends MeshInstance3D
## HD-2D: one pixel-art sprite standing in the 3D world. It reads the same sheet json the 2D game uses
## (cell, anchor, anims, frames, directions, mirror) and the matching bevel normal map under
## assets/lighting/normals/, so real 3D lights shade it. The quad is anchored at the sheet's foot point and leans
## back by `lean` radians to face the camera, which keeps texels square on screen.

const SHADER := preload("res://three_d/hd2d/pixel_sprite.gdshader")

var sheet: Dictionary = {}
var sheet_path := ""   ## the .json it came from
var tex: Texture2D
var cell := Vector2(64, 64)
var anchor := Vector2(32, 60)
var pixel_size := 1.0 / 32.0
var directions: Array = ["s"]
var mirror: Dictionary = {}
var mat: ShaderMaterial
var anim := ""
var frame := 0
var playing := true
var speed_scale := 1.0
var _t := 0.0
var _frames: Array = []
var _fps := 6.0
var _loop := true
var _side_left := false  ## a sheet with one drawn side ("faces": "side") keeps the side last shown for up and down


## A character sheet (assets/sprites/.../name.json with name.png beside it).
static func from_sheet(json_path: String, p_pixel_size: float, p_lean: float) -> PixelSprite3D:
	var s := PixelSprite3D.new()
	s.pixel_size = p_pixel_size
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (d is Dictionary):
		push_error("HD2D: no sheet at %s" % json_path)
		return s
	s.sheet = d
	s.sheet_path = json_path
	var png := json_path.get_base_dir().path_join(String(d.get("image", json_path.get_file().get_basename() + ".png")))
	s.tex = load(png)
	if s.tex is AtlasTexture:
		push_warning("HD2D: sheet %s is an AtlasTexture; frames assume a plain texture" % png)
	s.cell = Vector2(float(d["cell"][0]), float(d["cell"][1]))
	s.anchor = Vector2(float(d["anchor"][0]), float(d["anchor"][1]))
	s.directions = d.get("directions", ["s"])
	s.mirror = d.get("mirror", {})
	var nrm := png.replace("res://assets/sprites/", "res://assets/lighting/normals/sprites/")
	s._make(nrm if ResourceLoader.exists(nrm) else "", p_lean)
	return s


## A still card: one region of a texture, anchored at its bottom centre (props, buildings, trees).
static func card(p_tex: Texture2D, region: Rect2, p_pixel_size: float, p_lean: float, flip := false) -> PixelSprite3D:
	var s := PixelSprite3D.new()
	s.pixel_size = p_pixel_size
	# an AtlasTexture reaches the shader as its whole atlas, so sample the atlas at the sub-region instead
	while p_tex is AtlasTexture and (p_tex as AtlasTexture).atlas:
		region.position += (p_tex as AtlasTexture).region.position
		p_tex = (p_tex as AtlasTexture).atlas
	s.tex = p_tex
	s.cell = region.size
	s.anchor = Vector2(region.size.x / 2.0, region.size.y)
	s._make("", p_lean)
	var ts := p_tex.get_size()
	s.mat.set_shader_parameter(&"region", Vector4(region.position.x / ts.x, region.position.y / ts.y,
		region.size.x / ts.x, region.size.y / ts.y))
	s.mat.set_shader_parameter(&"flip_h", flip)
	s.playing = false
	return s


func _make(normal_path: String, p_lean: float) -> void:
	var q := QuadMesh.new()
	q.size = cell * pixel_size
	# put the sheet's foot anchor at the node origin, so the sprite stands on the ground and leans about its feet
	q.center_offset = Vector3((cell.x / 2.0 - anchor.x) * pixel_size, (anchor.y - cell.y / 2.0) * pixel_size, 0.0)
	mesh = q
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"albedo_tex", tex)
	if normal_path != "":
		mat.set_shader_parameter(&"normal_tex", load(normal_path))
		mat.set_shader_parameter(&"has_normal", true)
	mat.set_shader_parameter(&"soften", HD2DSprites.size < 1.0)
	material_override = mat
	rotation.x = -p_lean
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func set_tint(c: Color) -> void:
	mat.set_shader_parameter(&"tint", c)


func set_rim(v: float) -> void:
	mat.set_shader_parameter(&"rim_light", v)


## The drawn height in world units (0 when the sheet does not say).
func tall() -> float:
	return float(sheet.get("target_height", 0)) * pixel_size


## How much wider than the 15 px bodies the fights were tuned for this one is, each side (0 for the older sheets).
func girth() -> float:
	return maxf(0.0, float(sheet.get("body_width", 0)) * pixel_size * 0.5 - HD2DSprites.OLD_HALF) if sheet.has("body_width") else 0.0


func has_anim(base: String) -> bool:
	return (sheet.get("anims", {}) as Dictionary).has(base + "_e") or (sheet.get("anims", {}) as Dictionary).has(base + "_s")


## Plays `base` facing `dir` (s, se, e, ne, n, sw, w, nw). Falls back to the sheet's mirrored or nearest direction.
func play(base: String, dir: String, restart := false) -> void:
	var name_dir := _resolve(dir)
	var flip := bool(name_dir[1])
	var nm := "%s_%s" % [base, name_dir[0]]
	var anims: Dictionary = sheet.get("anims", {})
	if not anims.has(nm):
		nm = "%s_%s" % [base, "s"]
		if not anims.has(nm):
			return
	mat.set_shader_parameter(&"flip_h", flip)
	if nm == anim and not restart:
		return
	anim = nm
	var a: Dictionary = anims[nm]
	_frames = a.get("frames", [])
	_fps = float(a.get("fps", 6))
	_loop = bool(a.get("loop", true))
	frame = 0
	_t = 0.0
	_show()


func hold(f: int) -> void:
	frame = clampi(f, 0, maxi(0, _frames.size() - 1))
	_t = 0.0
	_show()


func _resolve(dir: String) -> Array:
	if String(sheet.get("faces", "")) == "side":
		if dir.contains("e"):
			_side_left = false
		elif dir.contains("w"):
			_side_left = true
		return ["e", _side_left]
	if directions.has(dir):
		return [dir, false]
	if mirror.has(dir):
		return [String(mirror[dir]), true]
	# 8 to 4 (or 3 + mirror): diagonals take their east/west side so the walk reads sideways
	var side := "e" if dir.contains("e") else ("w" if dir.contains("w") else "")
	if side == "w":
		return [String(mirror.get("w", "e")), mirror.has("w")]
	if side == "e" and directions.has("e"):
		return ["e", false]
	return [directions[0] if not directions.is_empty() else "s", false]


func _process(delta: float) -> void:
	if not playing or _frames.size() < 2:
		return
	_t += delta * speed_scale
	var step := 1.0 / maxf(1.0, _fps)
	while _t >= step:
		_t -= step
		if frame + 1 >= _frames.size():
			if _loop:
				frame = 0
		else:
			frame += 1
		_show()


func _show() -> void:
	if _frames.is_empty():
		return
	var fi := int(_frames[frame])
	var fr: Array = sheet.get("frames", [])
	if fi < 0 or fi >= fr.size():
		return
	var f: Dictionary = fr[fi]
	var ts := tex.get_size()
	mat.set_shader_parameter(&"region", Vector4(float(f["x"]) / ts.x, float(f["y"]) / ts.y,
		float(f["w"]) / ts.x, float(f["h"]) / ts.y))
