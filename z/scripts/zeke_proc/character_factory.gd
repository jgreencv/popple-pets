class_name ZCharacterFactory
extends RefCounted
## Resolves a character definition into one actor: Skeleton3D (same bones as ZekeBuild), the baked
## base body mesh bound with a Skin, and materials. Gameplay and the creator should both come
## through here so what you design is what spawns.
##
## def keys: body ("athletic" | "lean" | "broad"), look ("toon" | "gray"), skin_color, shorts_color

const SKIN := Color("74503c")


static func make(def := {}) -> Node3D:
	var zb := ZekeBuild.new()
	var root := zb.build_skeleton({})
	var skel: Skeleton3D = root.get_node("Skeleton3D")
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = load("res://z/models/body/body_%s.res" % str(def.get("body", "athletic")))
	var skin := Skin.new()
	for b in ZekeBuild.BONES:
		skin.add_named_bind(b[0], (zb.global_rest[b[0]] as Transform3D).affine_inverse())
	mi.skin = skin
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	var look := str(def.get("look", "toon"))
	for i in mi.mesh.get_surface_count():
		var nm: String = mi.mesh.surface_get_name(i)
		var col: Color = def.get("skin_color", SKIN) if nm == "skin" else def.get("shorts_color", Color("26304f"))
		mi.set_surface_override_material(i, gray_mat(nm) if look == "gray" else toon_mat(col, nm == "skin"))
	return root


static func gray_mat(nm: String) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.55, 0.55) if nm == "skin" else Color(0.3, 0.32, 0.38)
	m.roughness = 0.75
	return m


static func toon_mat(col: Color, is_skin: bool) -> Material:
	var white := ImageTexture.create_from_image(Image.create_from_data(1, 1, false, Image.FORMAT_RGBA8, PackedByteArray([255, 255, 255, 255])))
	var sm := ShaderMaterial.new()
	sm.shader = load("res://z/shaders/toon.gdshader")
	sm.set_shader_parameter("albedo_tex", white)
	sm.set_shader_parameter("tint", col)
	sm.set_shader_parameter("rim_amount", 0.35)
	sm.set_shader_parameter("ramp_soft", 0.05)
	sm.set_shader_parameter("ramp_edge", 0.02)
	sm.set_shader_parameter("saturation", 0.94)
	sm.set_shader_parameter("shadow_tint", Color(0.86, 0.6, 0.62) if is_skin else Color(0.72, 0.66, 0.84))
	var o := ShaderMaterial.new()
	o.shader = load("res://z/shaders/outline.gdshader")
	o.set_shader_parameter("width", 1.25)
	sm.next_pass = o
	return sm
