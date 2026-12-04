class_name HeroVisual
extends RefCounted
## Picks a hero's SpriteSet from data/visuals/ by (generation, hero, race, class), most specific first:
##   <gen>_<hero>_<race>_<class>.tres, <gen>_<hero>_<race>.tres, <gen>_<hero>.tres
## A set drawn for another race is recoloured with that race's placeholder tint (RaceData.tint), so non-Hunfolk
## heroes read as their race until their own art lands. Adding real race art = dropping a more specific .tres in.

const DIR := "res://data/visuals/"
## The art generation in use. "hero44" = v4.1 44 px sheets; "v5" = 64x96 / 112x120 production sheets.
const GENERATION := "hero44"

static var _cache: Dictionary = {}


static func _try(path: String) -> SpriteSet:
	if _cache.has(path):
		return _cache[path]
	var s: SpriteSet = null
	if ResourceLoader.exists(path):
		s = load(path) as SpriteSet
	_cache[path] = s
	return s


static func resolve(hero: String, race_id: String = "hunfolk", class_id: String = "", generation: String = GENERATION) -> SpriteSet:
	var base := DIR + generation + "_" + hero
	for p in [base + "_" + race_id + "_" + class_id + ".tres", base + "_" + race_id + ".tres", base + ".tres"]:
		var s := _try(p)
		if s == null:
			continue
		if s.race == "" or s.race != race_id:
			var rd := RaceClassDB.race(race_id)
			if rd != null and rd.tint_strength > 0.0:
				var t := s.duplicate() as SpriteSet
				t.tint = rd.tint
				t.tint_strength = rd.tint_strength
				return t
		return s
	push_warning("HeroVisual: no sprite set for %s/%s/%s" % [generation, hero, race_id])
	return null


## Apply a set's placeholder tint to a sprite that uses flash.gdshader.
static func apply_tint(mat: ShaderMaterial, s: SpriteSet) -> void:
	if mat == null or s == null:
		return
	mat.set_shader_parameter(&"recolor", s.tint_strength)
	mat.set_shader_parameter(&"recolor_color", s.tint)


## Load a set into an AnimatedSprite2D: frames, native-pixel scale, and (if it has a flash.gdshader material)
## the placeholder tint.
static func apply_to(spr: AnimatedSprite2D, s: SpriteSet) -> void:
	if spr == null or s == null:
		return
	SheetLoader.apply_to(spr, Array(s.sheets))
	spr.scale = Vector2(s.pixel_scale, s.pixel_scale)
	if spr.material is ShaderMaterial:
		apply_tint(spr.material as ShaderMaterial, s)
