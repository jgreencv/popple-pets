class_name VFX
extends RefCounted
## v5 VFX sheets (assets/sprites/v5/vfx-*.png, sprites/v5/README.md): slash arcs, the girl's orb / trail /
## impact, and the common hit spark and dust. One-shot AnimatedSprite2Ds drawn at native pixels (scale 0.5,
## since world units are 2 px of the 960x540 base). Lit pixels with no outline, so they sit on the unlit
## FX overlay when there is one.

const SLASH := "res://assets/sprites/v5/vfx-slash.png"
const ORB := "res://assets/sprites/v5/vfx-orb.png"
const COMMON := "res://assets/sprites/v5/vfx-common.png"
const PIXEL := 0.5


## Plays `anim` from `sheet` once at `pos` (world units) and frees itself. `dir` picks a directional row
## (slash rows are drawn s/se/e/ne/n, W-side facings flip). Returns the sprite (already added).
static func spawn(parent: Node, sheet: String, anim: String, pos: Vector2, dir := "", opts := {}) -> AnimatedSprite2D:
	var spr := AnimatedSprite2D.new()
	SheetLoader.apply_to(spr, sheet)
	spr.scale = Vector2(PIXEL, PIXEL)
	spr.position = pos
	spr.z_index = int(opts.get("z", 30))
	if opts.has("rotation"):
		spr.rotation = float(opts["rotation"])
	if opts.has("modulate"):
		spr.modulate = opts["modulate"]
	var host: Node = FX.overlay if (is_instance_valid(FX.overlay) and not opts.get("local", false)) else parent
	host.add_child(spr)
	if dir != "":
		SheetLoader.play_dir(spr, [anim], dir, true)
	else:
		spr.play(StringName(anim))
	if opts.has("speed"):
		spr.speed_scale = float(opts["speed"])  # v0.6: arcs keep pace with faster chain steps
	if not spr.sprite_frames.get_animation_loop(spr.animation):
		spr.animation_finished.connect(spr.queue_free)
	return spr


## Sword arc for slash1 / slash2 / rising, centred on the hero's feet + (facing * 18, -40) native px.
static func slash(parent: Node, which: String, feet: Vector2, facing: Vector2, dir: String, opts := {}) -> void:
	# v0.6.3 race sprites: opts "body" (HeroVisual.body_scale) lifts the arc to a taller race's hands (default 1.0)
	var bk := float(opts.get("body", 1.0))
	spawn(parent, SLASH, which, feet + Vector2(facing.x * 9.0, facing.y * 6.0 - 20.0) * bk, dir, opts)


static func hitspark(parent: Node, pos: Vector2) -> void:
	spawn(parent, COMMON, "hitspark", pos)


## Dodge-roll puff: anchor about 8 native px above the feet.
static func dust(parent: Node, feet: Vector2) -> void:
	spawn(parent, COMMON, "dust", feet + Vector2(0, -4), "", {"z": 0, "local": true})


static func impact(parent: Node, pos: Vector2) -> void:
	spawn(parent, ORB, "impact", pos)


## A looping orb (or trail, rotated to the travel angle) to parent under a projectile node.
static func orb_sprite(trail: bool, angle: float) -> AnimatedSprite2D:
	var spr := AnimatedSprite2D.new()
	SheetLoader.apply_to(spr, ORB)
	spr.scale = Vector2(PIXEL, PIXEL)
	spr.play(&"trail" if trail else &"orb")
	if trail:
		spr.rotation = angle
	return spr
