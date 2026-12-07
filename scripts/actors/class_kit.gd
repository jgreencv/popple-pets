class_name ClassKit
extends SocketOverlay
## The class a hero wears on the shared sheet (v06): the path weapon and hero piece (spear, bow, lantern staff,
## twin light spears, charm cord and knife, Shogun plates ...) as overlay sprites on the body sockets, plus the
## small code-drawn class effects: Light Bearer hand motes, Lumen Lancer glints, the Beast Tamer cord glow that
## grows with Bond Stack, and the tier 3 class aura.
## Art: assets/sprites/v06/kits.png (assets_src/v06/gen_class_kits.py). Which kit, colours and effect a class
## gets: data/visuals/class_looks.json through HeroVisual.class_look(). The carried weapon hides while an attack,
## cast or roll row plays (the sheet draws its own sword / staff there).
##
## STOPGAP: for weapons the sheet does not draw (spear, bow, light spears, knife) the body still plays the
## sheet's swing; on Hero.attacked this node adds the matching SkillFX so the hit reads as that weapon.
##
## v0.6.2 class weapons: when the hero wears a weapon set (SpriteSet.weapon, the sheet draws the weapon on the back
## and in the hands) the carried-weapon layers (WeaponSets.is_weapon_layer: the floating spear, the side bow, the
## boy's lantern staff, the knife or scabbard at the hip) are dropped and the swing stopgap above is off. Every other
## piece (mantle, pauldron, quiver, sash, pouch, plume, motes ...) stays.

const ATLAS := "res://data/visuals/class_kits.json"

var look: Dictionary = {}
var stacks := 0  ## Bond Stack count, pushed in by HeroLook (the kit never reads the Game autoload itself)
var hero_node: Node2D
var _fx: Node2D
var weapon_set := false  ## v0.6.2: the body sheet draws the weapon (no weapon overlay, no swing stopgap)


static func available(set_id: String, hero: String, class_id: String) -> bool:
	if not SocketOverlay.has_sockets(set_id):
		return false
	var kit: Variant = (SocketOverlay.read_json(ATLAS).get("kits", {}) as Dictionary).get(String(HeroVisual.class_look(class_id)["kit"]))
	return kit is Dictionary and (kit as Dictionary).has(hero)


func show_class(p_body: AnimatedSprite2D, set_id: String, hero: String, class_id: String, p_tier: int, p_weapon_set := false) -> void:
	look = HeroVisual.class_look(class_id, p_tier)
	var carry: Variant = HeroVisual.looks().get("carry_anims")
	if carry is Array:
		carry_anims = carry
	weapon_set = p_weapon_set
	bind(p_body, set_id, hero, ATLAS, String(look["kit"]), p_tier)
	if weapon_set:
		_drop_weapon_layers(String(look["kit"]), hero)


## v0.6.2 class weapons: remove the carried weapon from this hero's layers (the weapon set draws it).
func _drop_weapon_layers(kit_id: String, hero: String) -> void:
	var out := {}
	for d in layer_data:
		var keep: Array = []
		for e in (layer_data[d] as Array):
			if not WeaponSets.is_weapon_layer(kit_id, hero, e):
				keep.append(e)
		out[d] = keep
	layer_data = out
	_key = ""
	_sync()
	if _fx == null:
		_fx = Node2D.new()
		_fx.name = "ClassFx"
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_fx.material = m
		_fx.draw.connect(_draw_fx)
		add_child(_fx)


## Hero.attacked: add the weapon's own swing effect (see STOPGAP above).
func on_attacked(_kind: String) -> void:
	var swing := String(look.get("swing", ""))
	if weapon_set:
		return  # v0.6.2: the weapon set animates the real weapon
	if swing == "" or hero_node == null or not is_instance_valid(hero_node):
		return
	var d: Vector2 = hero_node.call("facing8") if hero_node.has_method("facing8") else Vector2.RIGHT
	var up := -absf(socket("hip").y) * body.scale.y if socket("hip") != Vector2.INF else -18.0
	var from := hero_node.global_position + Vector2(d.x * 8.0, d.y * 6.0 + up)
	var opts := {"dir": d, "life": 0.26}
	match swing:
		"spear_thrust":
			opts["r1"] = 46.0
		"bow_release":
			opts["life"] = 0.3
		"light_spear":
			opts["to"] = Vector2(d.x * 52.0, d.y * 44.0)
			opts["life"] = 0.3
		"knife":
			opts["to"] = Vector2(d.x * 40.0, d.y * 34.0)
			opts["life"] = 0.24
	SkillFX.spawn(hero_node.get_parent(), swing, from, opts)


func _process(delta: float) -> void:
	super(delta)
	if _fx:
		_fx.visible = shown
		_fx.queue_redraw()


func _px(p: Vector2, c: Color, s: float = 2.0) -> void:
	_fx.draw_rect(Rect2(p.round(), Vector2(s, s)), c)


func _draw_fx() -> void:
	if not shown:
		return
	var eff := String(look.get("effect", "none"))
	var hip := socket("hip")
	var hand := socket("hand")
	var off := socket("off")
	var back := socket("back")
	if hip == Vector2.INF:
		return
	var unit := absf(hip.y) / 35.0  # sizes follow the body, not fixed pixels
	match eff:
		"motes":
			# Light Bearer: motes circling both hands
			for i in 6:
				var c := hand if i % 2 == 0 else off
				if c == Vector2.INF:
					continue
				var a := _t * 3.0 + i * 1.9
				var p := c + Vector2(cos(a) * 7.0, sin(a * 1.3) * 5.0 - fmod(_t * 6.0 + i * 3.0, 9.0)) * unit
				_px(p, Color(1.0, 0.92, 0.6, 0.85))
				_px(p + Vector2(0, 2), Color(1.0, 0.75, 0.35, 0.35))
		"glint":
			# Lumen Lancer: sparks falling off the floating spears
			for i in 8:
				var sx := (-1.0 if i % 2 == 0 else 1.0) * 24.0 * unit
				var ph := fmod(_t * 0.9 + i * 0.37, 1.0)
				var p := Vector2(back.x + sx + sin(i * 5.0) * 3.0, back.y - 30.0 * unit + ph * 42.0 * unit)
				_px(p, Color(1.0, 0.96, 0.7, 0.9 * (1.0 - ph)))
		"sash_glow":
			# Beast Tamer: the charm cord lights up, one more charm per Bond Stack
			if stacks > 0:
				var sh := socket("sh_r")
				var hl := socket("hip_l")
				if sh != Vector2.INF and hl != Vector2.INF:
					var pulse := 0.55 + 0.25 * sin(_t * 6.0)
					for i in stacks:
						var p := sh.lerp(hl, 0.15 + 0.17 * i)
						_fx.draw_rect(Rect2((p - Vector2(2, 2)).round(), Vector2(5, 5)), Color(0.6, 1.0, 0.5, 0.35 * pulse))
						_px(p, Color(0.85, 1.0, 0.7, pulse + 0.2))
					_fx.draw_line(sh, hl, Color(0.6, 1.0, 0.5, 0.18 * pulse * stacks), 3.0)
	if bool(look.get("aura_on", false)) and String(look.get("aura", "")) != "":
		# tier 3: a quiet class aura (a ground ring in bands and a few rising specks)
		var col := Color(String(look["aura"]))
		var pulse := 0.5 + 0.5 * sin(_t * 2.2)
		for k in 3:
			var w := (26.0 - k * 5.0) * unit
			_fx.draw_rect(Rect2(Vector2(-w, -2.0 - k).round(), Vector2(w * 2.0, 2.0)), Color(col, (0.10 + 0.05 * k) * (0.6 + 0.4 * pulse)))
		for i in 5:
			var ph := fmod(_t * 0.45 + i * 0.21, 1.0)
			var p := Vector2(sin(i * 2.4 + _t * 0.7) * 20.0 * unit, -ph * absf(hip.y) * 2.2)
			_px(p, Color(col, 0.75 * (1.0 - ph)))
