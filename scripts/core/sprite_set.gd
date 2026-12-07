class_name SpriteSet
extends Resource
## One character's sprite sheets, picked by data (HeroVisual). Swapping art generations (44 px v4.1 heroes ->
## 64x96 v5 heroes) is a data change: point `sheets` at the new files and change HeroVisual.GENERATION.
##
## v5 (sprites/v5/README.md) ships two sheets per hero with the SAME feet anchor and pixel scale: a 64x96
## movement sheet (idle/walk/run) and a 112x120 action sheet (roll/hurt/slash/cast). SheetLoader merges any
## number of sheets into one SpriteFrames and lines every sheet's anchor up on the feet, so `sheets` simply lists both.

@export var id: StringName = &""
@export var generation: String = "hero44"
@export var hero: String = "boy"  ## boy | girl | any
@export var race: String = ""  ## "" = any race (placeholder: recoloured with the race tint)
@export var class_id: String = ""  ## "" = any class
## Sheet PNGs (each with a .json beside it), merged in order. Movement sheet first, then the action sheet.
@export var sheets: PackedStringArray = PackedStringArray()
@export var cells: Array[Vector2i] = []  ## informational: cell size per sheet (v5: 64x96, 112x120)
@export var height_px: int = 44  ## standing height in world units, for UI and battle placement
## Node scale that draws this art at its native pixel size. The game's world units are half-pixels of the
## 960x540 base (stretch scale 2), so 1x art (hero44) is 1.0 and native-resolution v5 art is 0.5.
@export var pixel_scale: float = 1.0
## Gameplay animation -> sheet animation candidates (first that exists wins). Lets hero.gd ask for "attack"
## while v5 calls it slash1 / cast, etc.
@export var anims: Dictionary = {}
## Placeholder recolour (flash.gdshader recolor) when this set is drawn for a race it was not drawn for.
@export var tint: Color = Color.WHITE
@export var tint_strength: float = 0.0
## v06 class colours (flash.gdshader swap_from / swap_to): exact sheet colours and what they become. Filled by
## HeroVisual.resolve from data/visuals/class_looks.json; at most HeroVisual.MAX_SWAPS pairs.
@export var palette_from: PackedColorArray = PackedColorArray()
@export var palette_to: PackedColorArray = PackedColorArray()
## True when the race tint was applied to the skin colours only (through the palette swap), so the whole-sprite
## recolour stays off and the class colours stay true.
@export var tint_skin_only: bool = false
## The look tier this set was resolved for (HeroVisual.look_tier): 1 clean-up, 2 adventure refit, 3 hero-forward.
@export var look_tier: int = 1
## Frame hints from the sheet JSON (hit_frame, iframes, release_frame), keyed by animation name.
@export var events: Dictionary = {}
## v0.6.1 races: true when the race's own look (plumes, tail, moss, antennae ...) is drawn into the sheets, so
## HeroLook adds no RaceTrait overlay and the race tag stays hidden (tools/gen_race_sets.py sets it).
@export var traits_baked: bool = false
## v0.6.2 class weapons: the weapon this set draws (sword | spear | bow | staff | knife; "" = not a weapon set).
## A weapon set draws the weapon on the back in idle / walk / run and in the hands in its action rows (draw, ready,
## the weapon's attack chain), so ClassKit hides its carried-weapon overlay and WeaponState runs sheathed / armed.
## Written by tools/gen_weapon_sets.py from assets/sprites/v062/manifest.json.
@export var weapon: String = ""
## "final" | "draft" | "stand-in" (the art manifest) or "placeholder" (gen_weapon_sets.py --placeholder fixture).
@export var weapon_status: String = ""
## v0.6.3 race sprites: final race art (assets/sprites/v063, cut from the approved concept art; written by
## tools/gen_weapon_sets.py). Drawn as is: no class palette swap, no race tint, no look-tier variant, and no
## ClassKit / RaceTrait overlay (the costume, race parts and weapon are all baked). Drawn at native pixels like v5,
## so it stands 1.25x the Hunfolk scale on purpose; height_px follows (UI, shadow and FX origins read it).
@export var art_final: bool = false
@export var art_version: String = ""  ## "v063" for the race sets above


func anim(name: String) -> Array:
	var a: Variant = anims.get(name)
	if a is Array and not (a as Array).is_empty():
		return a
	return [name]
