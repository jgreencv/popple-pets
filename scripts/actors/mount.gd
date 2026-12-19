class_name Mount
extends Node2D
## v0.4 mount Popple in the field (farm/mounts/MOUNTS.md): Akarima (ride), Whalesy (swim), Kazetsuru (fly).
## One AnimatedSprite2D swaps between the mount-only sheet and the ridden sheet for the hero (same cell and feet
## anchor, so mounting is a SpriteFrames swap). Drawn at native 960x540 pixels (node scale 0.5).
## While ridden the node is a child of the Hero (it y-sorts with the hero); the Hero hides its own sprite.
## Kazetsuru's fly rows are drawn fly_altitude px above the anchor: the node stays on the ground and draws a
## contact shadow; the stamina bar shows above the crane while airborne or below full.

var id := "akarima"
var hero_kind := "boy"
var ridden := false
var airborne := false
var stamina: MountRules.Stamina
var sprite: AnimatedSprite2D
var _shadow: Polygon2D
var _bar: Node2D
var _sheet := ""
var _rider_anchor: Dictionary = {}
var _dir := "s"
var _lift := 0.0  ## Kazetsuru takeoff ease: draws the fly rows this many world units lower, easing to 0


static func make(p_id: String, p_hero: String) -> Mount:
	var m := Mount.new()
	m.id = p_id
	m.hero_kind = p_hero
	return m


func _ready() -> void:
	_shadow = Polygon2D.new()
	var rx := {"akarima": 16.0, "whalesy": 26.0, "kazetsuru": 14.0}.get(id, 14.0) as float
	_shadow.polygon = Hero._ellipse(rx, rx * 0.3)
	_shadow.color = Color(0.1, 0.05, 0.16, 0.35) if id != "whalesy" else Color(0.85, 0.95, 1.0, 0.25)
	add_child(_shadow)
	sprite = AnimatedSprite2D.new()
	sprite.name = "Sprite"
	add_child(sprite)
	_bar = Node2D.new()
	_bar.z_index = 40
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	if MountRules.role(id) == "fly":
		stamina = MountRules.Stamina.for_mount(id)
	set_ridden(false)


func rider_sheet() -> String:
	var hunfolk := String((MountRules.info(id).get("ridden", {}) as Dictionary).get(hero_kind, ""))
	# v0.6.1 races: the race's own rider sheet when one exists (HeroVisual.rider_sheet), else the Hunfolk rider
	var g := (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Game")
	if g != null:
		return HeroVisual.rider_sheet(id, hero_kind, String(g.get("race")), hunfolk)
	# end v0.6.1 races
	return hunfolk


## Swap between the mount-only sheet and the ridden sheet.
func set_ridden(on: bool) -> void:
	ridden = on
	var path := rider_sheet() if on else String(MountRules.info(id).get("sheet", ""))
	if path == "" or path == _sheet:
		return
	_sheet = path
	var d := SheetLoader.apply_to(sprite, path)
	_rider_anchor = (d["meta"] as Dictionary).get("rider_anchor", {})
	play_state(false)


## Rider anchor (saddle top) in world units for the current frame: from the sheet JSON, flipped for W.
func rider_offset() -> Vector2:
	var a: Variant = _rider_anchor.get(String(sprite.animation))
	if not a is Array or (a as Array).is_empty():
		a = _rider_anchor.get("idle_" + _dir.substr(0, 1), _rider_anchor.values()[0] if not _rider_anchor.is_empty() else [[0, -60]])
	var arr: Array = a
	var f: Array = arr[clampi(sprite.frame, 0, arr.size() - 1)]
	var v := Vector2(float(f[0]), float(f[1])) * sprite.scale.x
	if sprite.flip_h:
		v.x = -v.x
	return v


## Plays idle / move (trot, swim, walk) / fly for the facing direction.
func play_state(moving: bool, facing: Vector2 = Vector2.ZERO) -> void:
	if facing.length() > 0.1:
		_dir = SheetLoader.dir8(facing)
	var move := String(MountRules.info(id).get("move", "trot"))
	var bases: Array = []
	if airborne:
		bases = ["fly"]
	elif moving:
		bases = [move, "walk"]
	else:
		bases = ["idle", move, "walk"]
	SheetLoader.play_dir(sprite, bases, _dir)
	# ridden Kazetsuru has no idle row: hold walk frame 0
	if not moving and not airborne and not sprite.sprite_frames.has_animation(StringName("idle_s")):
		sprite.stop()
		sprite.frame = 0
	sprite.speed_scale = 1.0


func play_once(base: String) -> void:
	SheetLoader.play_dir(sprite, [base, "idle"], _dir, true)


func set_airborne(on: bool) -> void:
	airborne = on
	if on:
		_lift = float(MountRules.info(id).get("fly_altitude", 96)) * 0.5 * 0.6
	play_state(false)


func _process(delta: float) -> void:
	if _lift > 0.0:
		_lift = maxf(0.0, _lift - delta * 90.0)
	sprite.position.y = _lift
	_shadow.scale = Vector2.ONE * (0.75 if airborne else 1.0)
	_bar.position = Vector2(0, -(78.0 if airborne else 50.0) + _lift)  # just above the rider's head
	_bar.queue_redraw()


func _draw_bar() -> void:
	if stamina == null or (not airborne and stamina.value >= stamina.max_value - 0.01):
		return
	var w := 30.0
	var k := stamina.value / stamina.max_value
	var col := Color("8fe0c8") if k > 0.3 else Color("ff9a6a")
	_bar.draw_rect(Rect2(-w / 2.0 - 1.0, -1.0, w + 2.0, 4.0), Color("1a1220"))
	_bar.draw_rect(Rect2(-w / 2.0, 0.0, w * k, 2.0), col)
	_bar.draw_rect(Rect2(-w / 2.0, 0.0, w * k, 0.5), col.lightened(0.4))


## Dismissed: two more idle frames, then fade out in a dust puff (Whalesy dives with its surface row first).
func vanish() -> void:
	set_ridden(false)
	play_state(false)
	if id == "whalesy" and sprite.sprite_frames.has_animation(&"surface_s"):
		play_once("surface")
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_callback(func() -> void: FX.dust_puff(get_parent(), global_position))
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(queue_free)
