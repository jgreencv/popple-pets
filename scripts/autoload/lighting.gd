extends Node
## v0.6 dynamic lighting autoload `Lighting` (docs/lighting/PLAN.md section 3; style bible section 8).
## Lights sit on the GROUND point of their source with height = z; floor pools are baked banded textures;
## lit sprites use lit_sprite.gdshader (superset of flash.gdshader) with generated normal maps.
## World px everywhere. Every function is safe to call when lighting is disabled or a node is already registered.
## Pure maths lives in LightingRules (scripts/core/lighting_rules.gd).

signal mood_changed(mood_id: StringName)
signal quality_changed(tier: int)
enum Quality { LOW, MED, HIGH }

const LEGACY_TEX := "res://assets/tiles/lantern_glow.tres"
const LIT_SHADER := "res://assets/shaders/lit_sprite.gdshader"
const FLASH_SHADER := "res://assets/shaders/flash.gdshader"
const TEX_DIR := "res://assets/lighting/"
const NORMAL_DIR := "res://assets/lighting/normals/"
const LAB_SCENE := "res://scenes/lighting/lighting_lab.tscn"
const HARD_CAP := 14          ## engine drops every light past 15 per canvas item; 1 spare for scene-owned lights
const FLASH_POOL := 4
const FLASH_RESERVED := 2     ## budget slots always kept free for flashes
const FLOOR_MASK := 1         ## floor / props / everything not lit by us: baked banded pools
const ACTOR_MASK := 2         ## lit actors only see the actor twin of each light (analytic falloff at the feet)
const RADIUS_CODE := 256.0    ## actor twin colour alpha = radius / RADIUS_CODE (decoded in lit_sprite.gdshader)
const ACTOR_REACH := 96.0     ## actor twin covers radius + this many px so tall sprites stay inside its texture
const VIEW_MARGIN := 64.0
const FADE_SEC := 0.25
const SLOW_FRAME_MS := 22.0
const SLOW_HOLD_SEC := 3.0
const LEGACY_LANTERN_RADIUS := 58.0  ## lantern_glow.tres at texture_scale 0.9
## Tuning of the lit sprite shader (PLAN 2.2 start values, tuned by eye against the legacy hero).
const SHADER_DEFAULTS := {"bands": 4.0, "wrap": 0.3, "lit_min": 0.35, "gain": 1.6, "rim": 0.8, "boost": 2.6, "cyl": 1.4}

var _data: Dictionary = {}
var _enabled := true
var _quality: int = Quality.MED
var _quality_forced := false
var _mood: StringName = &"dusk"
var _cur: Dictionary = {}
var _mood_tw: Tween

var _root: Node2D
var _camera: Camera2D
var _modulate: CanvasModulate
var _made_modulate := false
var _legacy_ambient := Color.WHITE
var _env: WorldEnvironment

var _entries: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _tex: Dictionary = {}
var _normals: Dictionary = {}
var _ct_cache: Dictionary = {}
var _flat_normal: Texture2D
var _actor_tex: Texture2D
var _lit_sprites: Array = []
var _lit_shader: Shader
var _unlit_mat: CanvasItemMaterial
var _halo_mat: CanvasItemMaterial

var _t := 0.0
var _tick_t := 0.0
var _tint := Color.WHITE  ## per-scene ambient tint (towns), blended into the mood ambient at _tint_mix
var _tint_mix := 0.0
var _active := 0
var _slow_t := 0.0
var _fell_back := false
var _auto_fallback := true


func _init() -> void:
	# the lit shader reads a global uniform: create it at runtime (no project.godot edit) before any use
	# (once per process: the autoload is created once; get_list() is editor-only, so no existence check)
	for g in [&"lighting_lift", &"lighting_key", &"lighting_key_dir", &"lighting_ambient"]:
		RenderingServer.global_shader_parameter_add(g, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(1, 1, 1, 1))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_data = LightingRules.load_data()
	_lit_shader = load(LIT_SHADER)
	_unlit_mat = CanvasItemMaterial.new()
	_unlit_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_halo_mat = CanvasItemMaterial.new()
	_halo_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_halo_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, Color8(128, 128, 0))  # flat normal, no rim (B = rim mask)
	_flat_normal = ImageTexture.create_from_image(img)
	var white := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	_actor_tex = ImageTexture.create_from_image(white)
	for k in ["pool", "soft", "spark", "window", "halo"]:
		var p: String = TEX_DIR + String(k) + ".png"
		_tex[k] = load(p) if ResourceLoader.exists(p) else null
	_tex["legacy"] = load(LEGACY_TEX)
	_cur = _mood_data(&"dusk")
	# test runs (--script) keep the tier they set; the auto fallback is for real play only
	_auto_fallback = not OS.get_cmdline_args().has("--script") and DisplayServer.get_name() != "headless"
	_quality = auto_quality()
	var lq := _arg("lq")
	if lq != "":
		_quality = LightingRules.tier_from_name(lq, _quality)
		_quality_forced = true
	_apply_lift()
	if _arg("scene") == "lightlab":
		_open_lab.call_deferred()


func _arg(name: String) -> String:
	var g := get_node_or_null(^"/root/Game")
	if g and g.has_method(&"url_param"):
		var v := String(g.url_param(name))
		if v != "":
			return v
	for a in OS.get_cmdline_user_args():  # desktop testing: -- --lq=low
		if a.begins_with("--" + name + "="):
			return a.get_slice("=", 1)
	return ""


func _open_lab() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if ResourceLoader.exists(LAB_SCENE):
		get_tree().change_scene_to_file(LAB_SCENE)


# ---------- scene setup ----------

## Once in a scene's _ready. Reuses the scene's CanvasModulate or adds one, adds the key light, adopts every
## PointLight2D in group "lanterns" (removing it from that group), applies the mood. opts: {"rig", "camera"}.
func attach(scene_root: Node2D, mood_id: StringName = &"", opts: Dictionary = {}) -> void:
	if scene_root == null:
		return
	if _root != scene_root:
		_detach()
		_root = scene_root
		_tint_mix = 0.0  # a new scene starts on the plain mood ambient unless it passes ambient_tint
		if not scene_root.tree_exiting.is_connected(_on_root_exiting):
			scene_root.tree_exiting.connect(_on_root_exiting.bind(scene_root), CONNECT_ONE_SHOT)
		_modulate = null
		if not is_instance_valid(FX.overlay):  # damage numbers and sparks stay full bright above the mood tint
			var ov := CanvasLayer.new()
			ov.name = "FXOverlay"
			ov.layer = 5
			ov.follow_viewport_enabled = true
			scene_root.add_child(ov)
			FX.overlay = ov
		for c in scene_root.find_children("*", "CanvasModulate", true, false):
			_modulate = c as CanvasModulate
			break
		_made_modulate = _modulate == null
		if _modulate == null:
			_modulate = CanvasModulate.new()
			_modulate.name = "LightingAmbient"
			_legacy_ambient = Color.WHITE
			scene_root.add_child(_modulate)
		else:
			_legacy_ambient = _modulate.color
		_flashes.clear()
		for i in FLASH_POOL:
			var fl := PointLight2D.new()
			fl.name = "LightingFlash%d" % i
			fl.visible = false
			fl.texture = _tex_for("spark")
			fl.range_item_cull_mask = FLOOR_MASK
			scene_root.add_child(fl)
			var tw := _make_twin(fl)
			_flashes.append({"light": fl, "twin": tw, "t": 0.0, "time": 0.0, "energy": 0.0, "busy": false, "radius": 40.0})
		if scene_root.is_inside_tree():
			for l in get_tree().get_nodes_in_group(&"lanterns"):
				if l is PointLight2D and (scene_root == l or scene_root.is_ancestor_of(l)):
					l.remove_from_group(&"lanterns")
					adopt_light(l, &"lantern")
					_light_prop(l.get_parent())
		_fell_back = false
		_slow_t = 0.0
	if opts.has("ambient_tint"):
		_tint = LightingRules.color(opts["ambient_tint"], Color.WHITE)
		_tint_mix = clampf(float(opts.get("tint_mix", 0.5)), 0.0, 1.0)
	if opts.get("camera") is Camera2D:
		_camera = opts["camera"]
	if opts.get("rig") is String and String(opts["rig"]) != "":
		apply_rig(scene_root, String(opts["rig"]))
	set_mood(mood_id if mood_id != &"" else (_mood if _data["moods"].has(_mood) else &"dusk"), 0.0)
	_apply_tier()
	_budget()
	_prewarm()


## Blend the mood ambient toward a scene colour (a town's palette tint). The tint gives the hue; the mood keeps
## its brightness, so night stays night. mix 0 = the plain mood, 1 = fully the scene's hue.
func set_ambient_tint(color: Color, mix: float = 0.5, blend_sec: float = 0.0) -> void:
	_tint = color
	var to := clampf(mix, 0.0, 1.0)
	if blend_sec <= 0.0 or not is_inside_tree():
		_tint_mix = to
		_apply_mood()
		return
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		_tint_mix = v
		_apply_mood(), _tint_mix, to, blend_sec)


func ambient_tint() -> Dictionary:
	return {"color": _tint, "mix": _tint_mix}


## A lantern's own post: lit as an upright sprite by the lantern twin (the floor pool sits at its base and
## would wash the base out while leaving the lamp head dark).
func _light_prop(prop: Node) -> void:
	if prop == null or prop.has_meta(&"lit_prop"):
		return
	prop.set_meta(&"lit_prop", true)
	for c in prop.get_children():
		if c is Sprite2D and (c.material == null):
			make_lit(c, null, {"rim": 0.0, "boost": 1.3})


func _on_root_exiting(root: Node2D) -> void:
	if root == _root:
		_detach()


func _detach() -> void:
	if _mood_tw and _mood_tw.is_valid():
		_mood_tw.kill()
	_root = null
	_camera = null
	_modulate = null
	_env = null
	_flashes.clear()
	for i in range(_lit_sprites.size() - 1, -1, -1):
		if not is_instance_valid(_lit_sprites[i]) or (_lit_sprites[i] as Node).is_queued_for_deletion():
			_lit_sprites.remove_at(i)
	# lights owned by the old scene are freed with it; lights elsewhere stay registered
	for i in range(_entries.size() - 1, -1, -1):
		var l: Variant = _entries[i]["light"]
		if not is_instance_valid(l) or (l as Node).is_queued_for_deletion():
			_entries.remove_at(i)


## Lights listed under "rigs" in lighting.json: [{"kind", "pos": [x, y], "z", ...overrides}].
func apply_rig(root: Node2D, rig_id: String) -> Array[PointLight2D]:
	var out: Array[PointLight2D] = []
	if root == null:
		return out
	for item in _data["rigs"].get(rig_id, []):
		var o: Dictionary = (item as Dictionary).duplicate()
		o["offset"] = LightingRules.vec2(o.get("pos"), Vector2.ZERO)
		if o.has("color"):
			o["color"] = LightingRules.color(o["color"], Color.WHITE)
		var l := add_light(root, StringName(String(o.get("kind", "lantern"))), o)
		if l:
			out.append(l)
	return out


## Every current and future child actor: make_lit on its sprite, add_shadow reusing its Polygon2D blob,
## make_unlit on its other CanvasItem children (HP bars, rings). Re-applies when a sprite's frames change.
func light_actors(container: Node, opts: Dictionary = {}) -> void:
	if container == null:
		return
	for c in container.get_children():
		_light_actor(c, opts)
	if not container.child_entered_tree.is_connected(_on_actor_added):
		container.child_entered_tree.connect(_on_actor_added.bind(opts))


func _on_actor_added(node: Node, opts: Dictionary) -> void:
	# actors build their sprite in _ready, which runs after child_entered_tree
	_light_actor.call_deferred(node, opts)


func _light_actor(actor: Node, opts: Dictionary = {}) -> void:
	if not is_instance_valid(actor) or not (actor is Node2D) or actor.has_meta(&"lit_actor"):
		return
	var sprite: CanvasItem = null
	if actor is AnimatedSprite2D:  # a bare sprite added straight to the container (story side-view scenes)
		actor.set_meta(&"lit_actor", true)
		make_lit(actor as CanvasItem, null, opts)
		return
	for c in actor.get_children():
		if (c is AnimatedSprite2D or c is Sprite2D) and _is_lit_material(c.material):
			sprite = c
			break
	if sprite == null:
		for c in actor.get_children():
			if c is AnimatedSprite2D and c.material == null:
				sprite = c
				break
	if sprite == null:
		return
	actor.set_meta(&"lit_actor", true)
	make_lit(sprite, null, opts)
	var blob: Polygon2D = null
	for c in actor.get_children():
		if c is Polygon2D:
			blob = c
			break
	var h := float(opts.get("height", 0.0))
	if h <= 0.0:
		h = _sprite_height(sprite)
	add_shadow(actor as Node2D, Vector2(8, 3), {"sprite": sprite, "blob": blob, "height": h})
	for c in actor.get_children():
		if c is PointLight2D and _find(c) < 0:  # an actor's own glow (FX.carry_light): budgeted, low priority
			adopt_light(c, &"carry")
			var i := _find(c)
			if i >= 0:
				_entries[i]["priority"] = 1
	for c in actor.get_children():
		if c == sprite or c == blob or c is Light2D or c is LitShadow or c is CollisionObject2D:
			continue
		if c is Node2D and not (c is AnimatedSprite2D or c is Sprite2D or c is Polygon2D):
			make_unlit(c)
		elif c is Control:
			make_unlit(c)


func _is_lit_material(m: Material) -> bool:
	if not (m is ShaderMaterial):
		return false
	var s := (m as ShaderMaterial).shader
	return s != null and (s.resource_path == FLASH_SHADER or s.resource_path == LIT_SHADER)


func _sprite_height(sprite: CanvasItem) -> float:
	if sprite is AnimatedSprite2D:
		var a := sprite as AnimatedSprite2D
		var h := -a.offset.y if not a.centered else 0.0
		if h <= 0.0 and a.sprite_frames and a.sprite_frames.has_animation(a.animation) and a.sprite_frames.get_frame_count(a.animation) > 0:
			h = a.sprite_frames.get_frame_texture(a.animation, 0).get_size().y * 0.5
		return clampf(h * absf(a.scale.y) * 0.85, 8.0, 80.0)
	if sprite is Sprite2D and (sprite as Sprite2D).texture:
		return clampf((sprite as Sprite2D).texture.get_size().y * absf((sprite as Sprite2D).scale.y) * 0.8, 8.0, 80.0)
	return 40.0


# ---------- moods and time of day ----------

func set_mood(mood_id: StringName, blend_sec: float = 0.0) -> void:
	if not _data["moods"].has(mood_id):
		push_warning("Lighting: unknown mood %s" % mood_id)
		return
	_mood = mood_id
	_blend_to(_mood_data(mood_id), blend_sec)
	mood_changed.emit(mood_id)


func mood() -> StringName:
	return _mood


func mood_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in _data["moods"]:
		out.append(String(k))
	return out


## 0..24, mixes dawn / day / dusk / night (LightingRules.HOUR_KEYS).
func set_time_of_day(hour: float, blend_sec: float = 0.0) -> void:
	var mix := LightingRules.hour_mix(hour)
	var target := LightingRules.blend_moods(_mood_data(mix["a"]), _mood_data(mix["b"]), mix["t"])
	var id: StringName = mix["a"] if float(mix["t"]) < 0.5 else mix["b"]
	var changed := id != _mood
	_mood = id
	_blend_to(target, blend_sec)
	if changed:
		mood_changed.emit(id)


func _mood_data(id: StringName) -> Dictionary:
	var m: Variant = _data.get("moods", {}).get(id)
	return m if m is Dictionary else LightingRules.DEFAULT_MOOD


func _blend_to(target: Dictionary, blend_sec: float) -> void:
	if _mood_tw and _mood_tw.is_valid():
		_mood_tw.kill()
	if blend_sec <= 0.0 or not is_inside_tree():
		_cur = target
		_apply_mood()
		return
	var from := _cur.duplicate()
	_mood_tw = create_tween()
	_mood_tw.tween_method(func(t: float) -> void:
		_cur = LightingRules.blend_moods(from, target, t)
		_apply_mood(), 0.0, 1.0, blend_sec).set_trans(Tween.TRANS_SINE)


func _tier() -> Dictionary:
	return _data["tiers"].get(_quality, LightingRules.DEFAULT_TIER)


func _apply_mood() -> void:
	var tier := _tier()
	var amb: Color = LightingRules.tint_ambient(_cur["ambient"], _tint, _tint_mix)
	var key_on := bool(tier["key_light"])
	if not key_on:  # LOW: the key light is folded into the ambient
		amb = amb + (_cur["key_color"] as Color) * float(_cur["key_energy"]) * 0.3
		amb.a = 1.0
	var shown := amb if _enabled else _legacy_ambient
	if is_instance_valid(_modulate):
		_modulate.color = shown
		_modulate.visible = _enabled or not _made_modulate
	# key light: evaluated in lit_sprite.gdshader on actors only (see the shader header)
	var kc: Color = (_cur["key_color"] as Color) * (float(_cur["key_energy"]) if key_on else 0.0)
	var dir: Vector2 = _cur["key_dir"]
	var z := clampf(float(_cur["key_z"]), 0.0, 1.0)
	var flat := dir.normalized() * sqrt(1.0 - z * z) if dir.length() > 0.001 else Vector2.ZERO
	RenderingServer.global_shader_parameter_set(&"lighting_key", Vector4(kc.r, kc.g, kc.b, 1.0))
	RenderingServer.global_shader_parameter_set(&"lighting_key_dir", Vector4(flat.x, flat.y, z, 0.0))
	RenderingServer.global_shader_parameter_set(&"lighting_ambient", Vector4(shown.r, shown.g, shown.b, 1.0))
	_apply_lift()
	_apply_glow()


func _apply_lift() -> void:
	var lift: Vector3 = _cur.get("lift", Vector3.ONE)
	var v := Vector4(lift.x, lift.y, lift.z, 1.0) if _enabled else Vector4(1, 1, 1, 0)
	RenderingServer.global_shader_parameter_set(&"lighting_lift", v)


func _apply_glow() -> void:
	var want := _enabled and _quality == Quality.HIGH and bool(_tier()["glow"]) and bool(_cur.get("glow", false)) \
		and is_instance_valid(_root)
	if want and not is_instance_valid(_env):
		if _root.find_children("*", "WorldEnvironment", true, false).is_empty():
			_env = WorldEnvironment.new()
			_env.name = "LightingGlow"
			var e := Environment.new()
			e.background_mode = Environment.BG_CANVAS
			e.glow_enabled = true
			e.glow_intensity = 0.5
			e.glow_hdr_threshold = 0.95
			e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
			_env.environment = e
			_root.add_child(_env)
	elif not want and is_instance_valid(_env):
		_env.queue_free()
		_env = null


# ---------- lights ----------

## kind: a key of "kinds" in data/lighting.json. opts override the preset: "offset" (ground point relative to
## parent), "z", "color", "energy", "radius", "flicker", "priority", "life", "halo", "emissive".
func add_light(parent: Node2D, kind: StringName, opts: Dictionary = {}) -> PointLight2D:
	var p: Dictionary = _kind(kind).duplicate()
	for k in ["z", "energy", "radius", "flicker", "life"]:
		if opts.has(k):
			p[k] = float(opts[k])
	if opts.has("priority"):
		p["priority"] = int(opts["priority"])
	if opts.has("color"):
		p["color"] = LightingRules.color(opts["color"], p["color"])
	if opts.has("halo"):
		p["halo"] = bool(opts["halo"])
	if opts.has("tex"):
		p["tex"] = String(opts["tex"])
	if String(p["tex"]) == "pool" and p.has("pool_tex"):  # kinds on flat painted walls ask for the smooth pool
		p["tex"] = String(p["pool_tex"])
	var l := PointLight2D.new()
	l.name = "Light_" + String(kind)
	l.position = LightingRules.vec2(opts.get("offset"), Vector2.ZERO)
	l.color = p["color"]
	l.energy = 0.0
	l.blend_mode = Light2D.BLEND_MODE_ADD
	var target := parent if parent != null else _root
	if target == null:
		var cs := get_tree().current_scene if is_inside_tree() else null
		target = cs as Node2D
	if target:
		target.add_child(l)
	var e := _register(l, kind, p, false)
	if bool(p["halo"]):
		_add_halo(e)
	if bool(opts.get("emissive", p["emissive"])) and parent != null:
		make_unlit(parent)
	_apply_entry_mode(e)
	return l


## Register a light a scene already has (its position is taken as the bulb; the light moves to the ground).
func adopt_light(light: PointLight2D, kind: StringName = &"lantern") -> void:
	if light == null or _find(light) >= 0:
		return
	var p: Dictionary = _kind(kind).duplicate()
	p["color"] = light.color
	if light.texture == _tex["legacy"] or light.texture == null:
		p["radius"] = LEGACY_LANTERN_RADIUS * light.texture_scale / 0.9
	var e := _register(light, kind, p, true)
	if light.is_in_group(&"lanterns"):
		light.remove_from_group(&"lanterns")
	if bool(p["halo"]) and kind == &"lantern":
		_add_halo(e)
	_apply_entry_mode(e)


func _register(l: PointLight2D, kind: StringName, p: Dictionary, adopted: bool) -> Dictionary:
	var legacy := {"pos": l.position, "texture": l.texture, "scale": l.texture_scale, "height": l.height,
		"energy": l.energy if adopted else float(p["energy"])}
	var z := float(p["z"])
	var ground := l.position
	if adopted:
		if l.position.y < -1.0:  # authored at the bulb: move to the ground point, keep the height
			z = -l.position.y
			ground = Vector2(l.position.x, 0.0)
		if legacy["texture"] == null:
			legacy["texture"] = _tex["legacy"]
	else:
		legacy["texture"] = _tex["legacy"]
		legacy["scale"] = 0.9 * float(p["radius"]) / LEGACY_LANTERN_RADIUS
		legacy["pos"] = l.position + Vector2(0, -z)
	var e := {"light": l, "kind": kind, "energy": float(p["energy"]), "flicker": float(p["flicker"]),
		"priority": int(p["priority"]), "z": z, "radius": float(p["radius"]), "tex": String(p["tex"]),
		"ground": ground, "legacy": legacy, "phase": float(l.get_instance_id() % 1000) * 0.37,
		"want": true, "fade": 0.0, "flick": 1.0, "life": float(p["life"]), "removing": false, "fade_rate": 1.0 / FADE_SEC,
		"pulse": 1.0, "pulse_t": 0.0, "pulse_time": 0.0, "halo": null, "adopted": adopted}
	e["twin"] = _make_twin(l)
	_entries.append(e)
	return e


## Lit actors cannot use the floor pool (Light2D textures are sampled at the pixel's real screen position, so
## a tall sprite's head would sample the pool far behind its feet). Each light gets a child twin on
## ACTOR_MASK with a plain white texture; lit_sprite.gdshader computes the banded falloff at the feet.
func _make_twin(l: PointLight2D) -> PointLight2D:
	var t := PointLight2D.new()
	t.name = "ActorLight"
	t.texture = _actor_tex
	t.range_item_cull_mask = ACTOR_MASK
	t.blend_mode = Light2D.BLEND_MODE_ADD
	t.energy = 0.0
	l.add_child(t)
	return t


func _sync_twin(t: Variant, l: PointLight2D, radius: float) -> void:
	if t == null or not is_instance_valid(t):
		return
	var tw := t as PointLight2D
	tw.visible = _enabled and l.visible
	if not tw.visible:
		return
	tw.energy = l.energy
	tw.height = l.height
	tw.color = Color(l.color.r, l.color.g, l.color.b, clampf(radius / RADIUS_CODE, 0.01, 1.0))
	tw.texture_scale = (radius + ACTOR_REACH) * 2.0 / 8.0


func _add_halo(e: Dictionary) -> void:
	var l: PointLight2D = e["light"]
	var h := Sprite2D.new()
	h.name = "Halo"
	h.texture = _tex_for("halo")
	h.material = _halo_mat
	h.light_mask = 0
	h.position = Vector2(0, -float(e["z"]))
	var s := clampf(float(e["radius"]) / 64.0, 0.5, 1.5)
	h.scale = Vector2(s, s)
	var c: Color = l.color
	h.modulate = Color(c.r, c.g, c.b, 0.55)
	h.z_index = 5
	l.add_child(h)
	e["halo"] = h


## Lit mode: ground point + height + banded pool; legacy mode: the scene's original circle at the bulb.
func _apply_entry_mode(e: Dictionary) -> void:
	var l: PointLight2D = e["light"]
	if not is_instance_valid(l):
		return
	if _enabled:
		var tex := _tex_for(String(e["tex"]))
		l.texture = tex
		var w := float(tex.get_width()) if tex else 128.0
		l.texture_scale = float(e["radius"]) * 2.0 / w
		l.height = float(e["z"])
		l.position = e["ground"]
		l.range_item_cull_mask = FLOOR_MASK
	else:
		var lg: Dictionary = e["legacy"]
		l.texture = lg["texture"]
		l.texture_scale = float(lg["scale"])
		l.height = float(lg["height"])
		l.position = lg["pos"]
		l.range_item_cull_mask = FLOOR_MASK | ACTOR_MASK  # legacy: one light lights everything
	var h: Variant = e["halo"]
	if h != null and is_instance_valid(h):
		(h as Node2D).visible = _enabled


func remove_light(light: PointLight2D, fade_sec: float = 0.15) -> void:
	var i := _find(light)
	if i < 0:
		if is_instance_valid(light):
			light.queue_free()
		return
	var e: Dictionary = _entries[i]
	_free_fallback(e)
	if fade_sec <= 0.0:
		_entries.remove_at(i)
		if is_instance_valid(light):
			light.queue_free()
		return
	e["removing"] = true
	e["fade_rate"] = 1.0 / fade_sec


## Energy pop that eases back over `time`.
func pulse(light: PointLight2D, mult: float, time: float) -> void:
	var i := _find(light)
	if i < 0:
		return
	var e: Dictionary = _entries[i]
	e["pulse"] = mult
	e["pulse_t"] = maxf(time, 0.01)
	e["pulse_time"] = maxf(time, 0.01)


func flash(pos: Vector2, color: Color = Color.WHITE, radius: float = 48.0, time: float = 0.18, energy: float = 1.6) -> void:
	if not _enabled or _flashes.is_empty():
		return
	var busy := 0
	for f in _flashes:
		if f["busy"]:
			busy += 1
	var allowed := maxi(FLASH_RESERVED, max_lights() - _active)
	var slot: Dictionary = {}
	if busy < allowed:
		for f in _flashes:
			if not f["busy"]:
				slot = f
				break
	if slot.is_empty():  # steal the flash closest to its end
		var best := -1.0
		for f in _flashes:
			if f["busy"] and float(f["t"]) / maxf(float(f["time"]), 0.001) > best:
				best = float(f["t"]) / maxf(float(f["time"]), 0.001)
				slot = f
	if slot.is_empty():
		return
	var l: PointLight2D = slot["light"]
	if not is_instance_valid(l):
		return
	l.global_position = pos
	l.color = color
	l.height = 12.0
	var tex := _tex_for("spark")
	l.texture = tex
	l.texture_scale = radius * 2.0 / (float(tex.get_width()) if tex else 64.0)
	l.energy = energy
	l.visible = true
	slot["radius"] = radius
	_sync_twin(slot.get("twin"), l, radius)
	slot["busy"] = true
	slot["t"] = 0.0
	slot["time"] = maxf(time, 0.02)
	slot["energy"] = energy
	_flash_burst(l, pos, color, radius, time)


## Additive burst sprite with every flash: reads even in bright moods where added light has no headroom.
func _flash_burst(l: PointLight2D, pos: Vector2, color: Color, radius: float, time: float) -> void:
	var host := l.get_parent() as Node2D
	if host == null or not is_inside_tree():
		return
	var h := Sprite2D.new()
	h.texture = _tex_for("halo")
	h.material = _halo_mat
	h.light_mask = 0
	h.z_index = 20
	host.add_child(h)
	h.global_position = pos + Vector2(0, -12)
	var s := clampf(radius / 64.0, 0.4, 1.6)
	h.scale = Vector2(s, s) * 0.6
	h.modulate = Color(color.r, color.g, color.b, 0.9)
	var tw := h.create_tween().set_parallel(true)
	var d := maxf(time, 0.12) * 1.6
	tw.tween_property(h, "scale", Vector2(s, s) * 1.15, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(h, "modulate:a", 0.0, d).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(h.queue_free)


## A flash coloured by the element's spell kind (`hit` when the element is empty or unknown).
func hit_flash(pos: Vector2, element: StringName = &"", strength: float = 1.0) -> void:
	var k := _kind(LightingRules.element_kind(element))
	var hit := _kind(&"hit")
	var s := clampf(strength, 0.2, 3.0)
	flash(pos, k["color"], float(hit["radius"]) * (0.75 + 0.25 * s), maxf(float(hit["life"]), 0.12) * (0.8 + 0.2 * s),
		float(hit["energy"]) * s)


## A light that follows a projectile or zone (child of `parent`); freed with it.
func spell_light(parent: Node2D, element: StringName, opts: Dictionary = {}) -> PointLight2D:
	var kind := LightingRules.element_kind(element)
	var o := opts.duplicate()
	if kind == &"hit" and not o.has("life"):
		o["life"] = -1.0
		o["tex"] = "pool"
	return add_light(parent, kind, o)


func _kind(kind: StringName) -> Dictionary:
	var k: Variant = _data.get("kinds", {}).get(kind)
	if k is Dictionary:
		return k
	return LightingRules.kind_from(String(kind), {})


func _tex_for(name: String) -> Texture2D:
	var t: Variant = _tex.get(name)
	return t if t != null else _tex.get("legacy")


func _find(light: Object) -> int:
	for i in _entries.size():
		if _entries[i]["light"] == light:
			return i
	return -1


# ---------- sprites ----------

## Sprite2D or AnimatedSprite2D. normal_tex null = normal_for(sheet). opts: "stand": bool = true, "rim": float.
## Idempotent; mutates the shared cached SpriteFrames once (atlas -> CanvasTexture) and re-applies when the
## sprite's frames change. A sprite carrying some other custom shader is left alone.
func make_lit(sprite: CanvasItem, normal_tex: Texture2D = null, opts: Dictionary = {}) -> void:
	if sprite == null or not is_instance_valid(sprite):
		return
	var mat: ShaderMaterial = null
	if sprite.material is ShaderMaterial:
		mat = sprite.material
		if mat.shader == null or mat.shader.resource_path == FLASH_SHADER:
			mat.shader = _lit_shader
		elif mat.shader != _lit_shader:
			return  # another farm's shader (evo silhouette ...): keep it
	elif sprite.material == null or (sprite.material is CanvasItemMaterial and (sprite.material as CanvasItemMaterial).light_mode == CanvasItemMaterial.LIGHT_MODE_NORMAL):
		mat = ShaderMaterial.new()
		mat.shader = _lit_shader
		sprite.material = mat
	else:
		return
	for k in SHADER_DEFAULTS:
		mat.set_shader_parameter(k, SHADER_DEFAULTS[k])
	mat.set_shader_parameter(&"stand", 1.0 if bool(opts.get("stand", true)) else 0.0)
	mat.set_shader_parameter(&"body_half", _body_half(sprite))
	mat.set_shader_parameter(&"rim", float(opts.get("rim", SHADER_DEFAULTS["rim"])))
	if opts.has("boost"):
		mat.set_shader_parameter(&"boost", float(opts["boost"]))
	sprite.light_mask = ACTOR_MASK if _enabled else FLOOR_MASK | ACTOR_MASK
	if not _lit_sprites.has(sprite):
		_lit_sprites.append(sprite)
	if sprite is AnimatedSprite2D:
		var a := sprite as AnimatedSprite2D
		if a.sprite_frames:
			_wrap_frames(a.sprite_frames, normal_tex)
		if not a.sprite_frames_changed.is_connected(_on_frames_changed):
			a.sprite_frames_changed.connect(_on_frames_changed.bind(a, normal_tex, opts))
	elif sprite is Sprite2D:
		var s := sprite as Sprite2D
		if s.texture and not (s.texture is CanvasTexture):
			if s.texture is AtlasTexture:
				var at := (s.texture as AtlasTexture).duplicate() as AtlasTexture
				if not (at.atlas is CanvasTexture):
					at.atlas = _canvas_tex(at.atlas, normal_tex)
				s.texture = at
			else:
				s.texture = _canvas_tex(s.texture, normal_tex)
		if not s.texture_changed.is_connected(_on_texture_changed):
			s.texture_changed.connect(_on_texture_changed.bind(s, normal_tex, opts))


## Half the body width in the sprite's local px (about a quarter of the frame width).
func _body_half(sprite: CanvasItem) -> float:
	var tex: Texture2D = null
	if sprite is AnimatedSprite2D:
		var a := sprite as AnimatedSprite2D
		if a.sprite_frames and a.sprite_frames.has_animation(a.animation) and a.sprite_frames.get_frame_count(a.animation) > 0:
			tex = a.sprite_frames.get_frame_texture(a.animation, 0)
	elif sprite is Sprite2D:
		tex = (sprite as Sprite2D).texture
	return clampf(tex.get_width() * 0.22, 4.0, 64.0) if tex else 12.0


func _on_frames_changed(a: AnimatedSprite2D, normal_tex: Texture2D, opts: Dictionary) -> void:
	if is_instance_valid(a) and a.sprite_frames and not a.sprite_frames.has_meta(&"lit"):
		make_lit.call_deferred(a, normal_tex, opts)


func _on_texture_changed(s: Sprite2D, normal_tex: Texture2D, opts: Dictionary) -> void:
	if is_instance_valid(s) and s.texture and not (s.texture is CanvasTexture) and not (s.texture is AtlasTexture and (s.texture as AtlasTexture).atlas is CanvasTexture):
		make_lit.call_deferred(s, normal_tex, opts)


func _wrap_frames(sf: SpriteFrames, normal_tex: Texture2D) -> void:
	if sf.has_meta(&"lit"):
		return
	sf.set_meta(&"lit", true)
	for anim in sf.get_animation_names():
		for i in sf.get_frame_count(anim):
			var tex := sf.get_frame_texture(anim, i)
			if tex is AtlasTexture:
				var at := tex as AtlasTexture
				if at.atlas and not (at.atlas is CanvasTexture):
					at.atlas = _canvas_tex(at.atlas, normal_tex)
			elif tex and not (tex is CanvasTexture):
				sf.set_frame(anim, i, _canvas_tex(tex, normal_tex), sf.get_frame_duration(anim, i))


func _canvas_tex(tex: Texture2D, normal_tex: Texture2D) -> Texture2D:
	if tex == null or tex is CanvasTexture:
		return tex
	var key := tex.get_instance_id()
	if normal_tex == null and _ct_cache.has(key):
		return _ct_cache[key]
	var ct := CanvasTexture.new()
	ct.diffuse_texture = tex
	var n := normal_tex if normal_tex != null else normal_for(tex.resource_path)
	ct.normal_texture = n if n != null else _flat_normal
	if normal_tex == null:
		_ct_cache[key] = ct
	return ct


## Unshaded: ignores the ambient and every light (grid overlays, HP bars, FX numbers).
func make_unlit(node: CanvasItem) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.material == null or node.material is CanvasItemMaterial:
		node.material = _unlit_mat
	node.light_mask = 0


## The generated map for a sheet (res://assets/X.png -> res://assets/lighting/normals/X.png) or null.
func normal_for(texture_path: String) -> Texture2D:
	if texture_path == "" or not texture_path.begins_with("res://assets/"):
		return null
	if _normals.has(texture_path):
		return _normals[texture_path]
	var p := NORMAL_DIR + texture_path.trim_prefix("res://assets/")
	var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
	_normals[texture_path] = t
	return t


## opts: "sprite": CanvasItem (silhouette source), "blob": Polygon2D (reuse), "height": float (actor px).
func add_shadow(actor: Node2D, size: Vector2 = Vector2(8, 3), opts: Dictionary = {}) -> Node2D:
	if actor == null or not is_instance_valid(actor):
		return null
	for c in actor.get_children():
		if c is LitShadow:
			return c
	var blob: Polygon2D = opts.get("blob") if opts.get("blob") is Polygon2D else null
	if blob == null:
		blob = Polygon2D.new()
		blob.name = "Shadow"
		var pts := PackedVector2Array()
		for i in 16:
			var a := TAU * i / 16.0
			pts.append(Vector2(cos(a) * size.x, sin(a) * size.y))
		blob.polygon = pts
		blob.color = Color(0.1, 0.05, 0.16, 0.35)
		actor.add_child(blob)
		actor.move_child(blob, 0)
	var sh := LitShadow.new()
	sh.blob = blob
	sh.blob_size = size
	sh.sprite = opts.get("sprite") if opts.get("sprite") is CanvasItem else null
	sh.height = float(opts.get("height", 40.0))
	actor.add_child(sh)
	actor.move_child(sh, blob.get_index() + 1)
	return sh


## Weight-blended shadow of the two strongest lights at a ground point: Vector3(vec.x, vec.y, alpha).
func _shadow_for(pos: Vector2, height: float) -> Vector3:
	var w1 := 0.0
	var w2 := 0.0
	var s1 := Vector2.ZERO
	var s2 := Vector2.ZERO
	var scale := float(_cur.get("light_scale", 1.0))
	for e in _entries:
		var l: Variant = e["light"]
		if not is_instance_valid(l) or not (l as PointLight2D).visible or float(e["fade"]) < 0.05:
			continue
		var lp := (l as PointLight2D).global_position
		var w := LightingRules.light_weight(lp.distance_to(pos), float(e["radius"]), float(e["energy"]) * float(e["fade"]) * scale)
		if w <= 0.001:
			continue
		var sv := LightingRules.shadow_vector(pos, lp, float(e["z"]), height)
		if w > w1:
			w2 = w1
			s2 = s1
			w1 = w
			s1 = sv
		elif w > w2:
			w2 = w
			s2 = sv
	var mood_dir: Vector2 = _cur.get("shadow_dir", Vector2(-0.5, 0.3))
	var msv := mood_dir.normalized() * minf(height * 0.45, LightingRules.SHADOW_CAP) if mood_dir.length() > 0.001 else Vector2.ZERO
	var malpha := float(_cur.get("shadow_alpha", 0.3))
	var total := w1 + w2
	if total <= 0.001:
		return Vector3(msv.x, msv.y, malpha)
	var psv := (s1 * w1 + s2 * w2) / total
	var k := clampf(total, 0.0, 1.0)
	var sv := msv.lerp(psv, k)
	return Vector3(sv.x, sv.y, lerpf(malpha, 0.38, k))


## LightOccluder2D for walls / pillars; null below HIGH (flat ground-plane shadows only suit walls).
func add_occluder(parent: Node2D, polygon: PackedVector2Array) -> LightOccluder2D:
	if parent == null or _quality < Quality.HIGH or not _enabled or polygon.size() < 3:
		return null
	var o := LightOccluder2D.new()
	var op := OccluderPolygon2D.new()
	op.polygon = polygon
	o.occluder = op
	parent.add_child(o)
	return o


# ---------- quality and switches ----------

func quality() -> int:
	return _quality


func set_quality(tier: int) -> void:
	_quality = clampi(tier, Quality.LOW, Quality.HIGH)
	_quality_forced = true
	_apply_tier()
	quality_changed.emit(_quality)


## LOW if Game.wants_touch() or a mobile browser; MED on desktop web; HIGH on native desktop.
func auto_quality() -> int:
	var touch := false
	var g := get_node_or_null(^"/root/Game")
	if g and g.has_method(&"wants_touch"):
		touch = bool(g.wants_touch())
	var mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	return LightingRules.tier_for(touch, mobile, OS.has_feature("web"))


func max_lights() -> int:
	return mini(int(_tier()["max_lights"]), HARD_CAP)


## Silhouette shadows (MED+).
func shadows_enabled() -> bool:
	return _enabled and bool(_tier()["silhouette"])


## false = legacy look (flat lantern circles at the bulb, no bevel, round blobs, no key light): a kill switch
## and the "before" half of before/after shots.
func set_enabled(on: bool) -> void:
	_enabled = on
	for e in _entries:
		_apply_entry_mode(e)
		var l: Variant = e["light"]
		if is_instance_valid(l):
			_sync_twin(e.get("twin"), l, float(e["radius"]))
	for i in range(_lit_sprites.size() - 1, -1, -1):
		var sp: Variant = _lit_sprites[i]
		if not is_instance_valid(sp):
			_lit_sprites.remove_at(i)
		else:
			(sp as CanvasItem).light_mask = ACTOR_MASK if on else FLOOR_MASK | ACTOR_MASK
	if not on:
		for f in _flashes:
			f["busy"] = false
			if is_instance_valid(f["light"]):
				(f["light"] as PointLight2D).visible = false
				_sync_twin(f.get("twin"), f["light"], 1.0)
	_apply_mood()
	_budget()


func is_enabled() -> bool:
	return _enabled


func stats() -> Dictionary:
	var busy := 0
	for f in _flashes:
		if f["busy"]:
			busy += 1
	return {"lights": _entries.size(), "active": _active + busy, "tier": _quality, "mood": String(_mood),
		"enabled": _enabled, "flashes": busy}


func _apply_tier() -> void:
	_tick_t = 999.0
	_apply_mood()
	_budget()


# ---------- runtime ----------

func _process(delta: float) -> void:
	_t += delta
	_tick_t += delta
	if _tick_t >= float(_tier()["tick"]):
		_tick_t = 0.0
		_budget()
		for e in _entries:
			var f := float(e["flicker"])
			e["flick"] = 1.0 + f * (0.6 * sin(_t * 7.3 + float(e["phase"])) + 0.4 * sin(_t * 13.1 + float(e["phase"]) * 1.7)) if f > 0.0 else 1.0
	var scale := float(_cur.get("light_scale", 1.0))
	for i in range(_entries.size() - 1, -1, -1):
		var e: Dictionary = _entries[i]
		var l: Variant = e["light"]
		if not is_instance_valid(l):
			_free_fallback(e)
			_entries.remove_at(i)
			continue
		var pl := l as PointLight2D
		if float(e["life"]) > 0.0:
			e["life"] = float(e["life"]) - delta
			if float(e["life"]) <= 0.0:
				e["removing"] = true
				e["fade_rate"] = 1.0 / 0.1
		var target := 0.0 if bool(e["removing"]) or not bool(e["want"]) else 1.0
		e["fade"] = move_toward(float(e["fade"]), target, delta * float(e["fade_rate"]))
		if bool(e["removing"]) and float(e["fade"]) <= 0.0:
			_entries.remove_at(i)
			pl.queue_free()
			continue
		if target == 0.0 and float(e["fade"]) <= 0.0 and float(e["pulse_t"]) <= 0.0:
			if pl.visible:  # budgeted out: hide once, then skip it (big towns register 100+ lights)
				pl.visible = false
			continue
		var p := 1.0
		if float(e["pulse_t"]) > 0.0:
			e["pulse_t"] = maxf(0.0, float(e["pulse_t"]) - delta)
			var k := float(e["pulse_t"]) / float(e["pulse_time"])
			p = 1.0 + (float(e["pulse"]) - 1.0) * k * k
		if _enabled:
			pl.energy = float(e["energy"]) * scale * float(e["flick"]) * float(e["fade"]) * p
		else:  # today's flicker loop (world.gd) for the legacy look
			pl.energy = float(e["legacy"]["energy"]) * (0.94 + 0.06 * sin(_t * 7.0 + pl.global_position.x * 0.1)) * float(e["fade"]) * p
		pl.visible = float(e["fade"]) > 0.01
		_sync_twin(e.get("twin"), pl, float(e["radius"]))
	for f in _flashes:
		if not f["busy"]:
			continue
		var fl: Variant = f["light"]
		if not is_instance_valid(fl):
			f["busy"] = false
			continue
		f["t"] = float(f["t"]) + delta
		var r := 1.0 - float(f["t"]) / float(f["time"])
		if r <= 0.0:
			f["busy"] = false
			(fl as PointLight2D).visible = false
		else:
			(fl as PointLight2D).energy = float(f["energy"]) * r * r
		_sync_twin(f.get("twin"), fl as PointLight2D, float(f["radius"]))
	_watch_frame_time(delta)


## Each tier tick: keep only the best N lights near the camera rect (priority, then distance) on.
func _budget() -> void:
	var rect := _view_rect()
	var center := rect.get_center()
	var cands: Array = []
	var idx: Array[int] = []
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		e["want"] = false
		var l: Variant = e["light"]
		if not is_instance_valid(l) or bool(e["removing"]) or not (l as Node).is_inside_tree():
			continue
		var pos := (l as Node2D).global_position
		var r := float(e["radius"])
		if rect.grow(VIEW_MARGIN + r).has_point(pos):
			cands.append({"priority": int(e["priority"]), "dist": pos.distance_to(center), "kind": e["kind"]})
			idx.append(i)
	var picks := LightingRules.pick_budget(cands, max_lights() - FLASH_RESERVED)
	_update_fallbacks(idx, picks)
	var shadows_left := int(_tier()["occluders"]) if _enabled else 0
	for j in picks:
		var e: Dictionary = _entries[idx[j]]
		e["want"] = true
		var pl := e["light"] as PointLight2D
		var sh := shadows_left > 0
		if sh:
			shadows_left -= 1
		if pl.shadow_enabled != sh:
			pl.shadow_enabled = sh
			pl.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_active = picks.size()
	# a tier drop can leave more flashes running than the budget allows: end the oldest
	var busy := 0
	for f in _flashes:
		if f["busy"]:
			busy += 1
	var spare := maxi(FLASH_RESERVED, max_lights() - _active)
	while busy > spare:
		var oldest: Dictionary = {}
		for f in _flashes:
			if f["busy"] and (oldest.is_empty() or float(f["t"]) > float(oldest["t"])):
				oldest = f
		oldest["busy"] = false
		if is_instance_valid(oldest["light"]):
			(oldest["light"] as PointLight2D).visible = false
			_sync_twin(oldest.get("twin"), oldest["light"], 1.0)
		busy -= 1


## Lamps the budget cuts while they are on screen keep a cheap additive halo at the bulb (no light slot), so a cut
## lamp still reads as lit on LOW. The halo hangs off the light's parent: the light itself is hidden when cut.
const FALLBACK_KINDS := [&"lantern", &"torch", &"street_lamp", &"monitor"]


func _free_fallback(e: Dictionary) -> void:
	var h: Variant = e.get("fallback")
	if h != null and is_instance_valid(h):
		(h as Node).queue_free()
	e.erase("fallback")


func _update_fallbacks(idx: Array[int], picks: PackedInt32Array) -> void:
	var picked := {}
	for j in picks:
		picked[idx[j]] = true
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var cut := _enabled and idx.has(i) and not picked.has(i) and FALLBACK_KINDS.has(e["kind"]) and not bool(e["removing"])
		var h: Variant = e.get("fallback")
		if cut and (h == null or not is_instance_valid(h)):
			var l := e["light"] as PointLight2D
			var host := l.get_parent() as Node2D if is_instance_valid(l) else null
			if host == null:
				continue
			var spr := Sprite2D.new()
			spr.name = "LampHalo"
			spr.texture = _tex_for("halo")
			spr.material = _halo_mat
			spr.light_mask = 0
			spr.z_index = 5
			spr.position = l.position + Vector2(0, -float(e["z"]))
			var sc := clampf(float(e["radius"]) / 64.0, 0.5, 1.4)
			spr.scale = Vector2(sc, sc)
			spr.modulate = Color(l.color.r, l.color.g, l.color.b, 0.5)
			host.add_child(spr)
			e["fallback"] = spr
			h = spr
		if h != null and is_instance_valid(h):
			(h as CanvasItem).visible = cut


func _view_rect() -> Rect2:
	var vp := get_viewport() if is_inside_tree() else null
	if vp == null:
		return Rect2(-1e6, -1e6, 2e6, 2e6)
	var size := vp.get_visible_rect().size
	if is_instance_valid(_camera) and _camera.is_inside_tree():
		var z := _camera.zoom
		var s := Vector2(size.x / maxf(z.x, 0.001), size.y / maxf(z.y, 0.001))
		return Rect2(_camera.get_screen_center_position() - s / 2.0, s)
	var inv := vp.get_canvas_transform().affine_inverse()
	return inv * Rect2(Vector2.ZERO, size)


## Average frame time above 22 ms for 3 s drops one tier, once per scene; never raises by itself.
func _watch_frame_time(delta: float) -> void:
	if not _auto_fallback or _fell_back or _quality_forced or _quality == Quality.LOW or not is_instance_valid(_root):
		return
	if delta * 1000.0 > SLOW_FRAME_MS and delta < 0.5:
		_slow_t += delta
		if _slow_t >= SLOW_HOLD_SEC:
			_fell_back = true
			_quality = _quality - 1
			_apply_tier()
			quality_changed.emit(_quality)
	else:
		_slow_t = maxf(0.0, _slow_t - delta * 2.0)


## Draw one lit sprite + one light + one halo + one silhouette for a frame so the shader variants compile
## before play (web compiles synchronously on first use).
func _prewarm() -> void:
	if not is_instance_valid(_root) or not _root.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var holder := Node2D.new()
	holder.name = "LightingPrewarm"
	holder.position = _view_rect().get_center()
	holder.modulate = Color(1, 1, 1, 0.01)
	_root.add_child(holder)
	var s := Sprite2D.new()
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	s.texture = _canvas_tex(ImageTexture.create_from_image(img), null)
	var m := ShaderMaterial.new()
	m.shader = _lit_shader
	s.material = m
	s.light_mask = 1 | ACTOR_MASK
	holder.add_child(s)
	var l := PointLight2D.new()
	l.texture = _tex_for("pool")
	l.energy = 0.01
	l.texture_scale = 0.1
	holder.add_child(l)
	var h := Sprite2D.new()
	h.texture = _tex_for("halo")
	h.material = _halo_mat
	holder.add_child(h)
	var sil := Sprite2D.new()
	sil.texture = ImageTexture.create_from_image(img)
	var sm := ShaderMaterial.new()
	sm.shader = load(LitShadow.SIL_SHADER)
	sil.material = sm
	holder.add_child(sil)
	get_tree().create_timer(0.1).timeout.connect(func() -> void:
		if is_instance_valid(holder):
			holder.queue_free())
