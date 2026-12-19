class_name HeroVisual
extends RefCounted
## Picks a hero's SpriteSet from data/visuals/ by (generation, hero, race, class, look tier), most specific first:
##   <gen>_<hero>_<race>_<class>.tres, <gen>_<hero>_<race>.tres, <gen>_<hero>_<class>.tres, <gen>_<hero>.tres
## and, when a look tier is given, each of those with a `_t<tier>` suffix before the plain file
## (v5_boy_t2.tres, v5_girl_blade_master_t3.tres ...). Real race, class or tier sheets drop in with no code change.
## Paths are tried stem by stem (stem_t<tier>, then stem), so a race sheet always beats a non-race tier sheet.
##
## v0.6.1 races: a baked race set (v5_<hero>_<race>.tres, written by tools/gen_race_sets.py from
## assets/sprites/v061; its `race` equals the race asked for, `traits_baked` true) is drawn as is: no race tint,
## class colours still swapped (class_looks.json sets[<its id>].parts = the v5 clothing hexes it keeps), and
## HeroLook adds no RaceTrait overlay. A race with no baked set falls back to the shared v5_<hero> sheet with the
## skin tint + RaceTrait overlay below, exactly as in v0.6.
##
## v0.6.2 class weapons: a class with a weapon (WeaponSets.weapon_for, data/visuals/class_weapons.json) resolves to
## its weapon set v5_<hero>_w_<weapon>.tres (tools/gen_weapon_sets.py from assets/sprites/v062) right after a
## <race>_<class> sheet; a non-Hunfolk race only to a v5_<hero>_<race>_w_<weapon>.tres drawn for it (else it keeps
## its race sheet + ClassKit overlay). No weapon set file = exactly the lookup below.
##
## v0.6.3 race sprites: a non-Hunfolk race with final art (v5_<hero>_<race>_w_<weapon>.tres, SpriteSet.art_final,
## tools/gen_weapon_sets.py from assets/sprites/v063) resolves to it before anything else, for every class and tier:
## the weapon is WeaponSets.race_weapon(race, class) (the class's own weapon if the race has it, else the race's
## default), and the set is returned as is (no palette swap, no tint, no tier variant). race_art() is that lookup.
##
## Until those sheets exist the shared sheet is dressed by data (data/visuals/class_looks.json):
##   * class colours: a palette swap of the sheet's cape / sash / legs / trim colours (flash.gdshader swap_*),
##   * race: the RaceData tint on the skin colours only (so class colours stay true); a set with no skin list
##     falls back to the old whole-sprite tint,
##   * look tier: richer trim colours here, more kit pieces in ClassKit.
##
## LOOK TIER (the one place it is defined; menus and the bag read it from here):
##   LOOK_TIER_LEVELS, look_tier(level) -> 1..3, look_tier_name(tier), look_tier_min_level(tier).

const DIR := "res://data/visuals/"
const LOOKS_PATH := "res://data/visuals/class_looks.json"
## The art generation in use. "hero44" = v4.1 44 px sheets; "v5" = 64x96 / 112x120 production sheets.
const GENERATION := "v5"
## Hero level at which each look tier starts: tier 1 from Lv 1, tier 2 from Lv 36, tier 3 from Lv 60.
const LOOK_TIER_LEVELS := [1, 36, 60]
const LOOK_TIER_NAMES := ["Clean-up", "Adventure refit", "Hero-forward"]
const MAX_SWAPS := 16  ## flash.gdshader swap_from / swap_to size

static var _cache: Dictionary = {}
static var _resolved: Dictionary = {}
static var _looks: Dictionary = {}
static var _looks_loaded := false
const RIDERS_PATH := "res://data/visuals/race_riders.json"
static var _riders: Dictionary = {}
static var _riders_loaded := false


## The look tier (1..3) a hero of this level wears.
static func look_tier(level: int) -> int:
	var tier := 1
	for i in LOOK_TIER_LEVELS.size():
		if level >= int(LOOK_TIER_LEVELS[i]):
			tier = i + 1
	return tier


## Display name of a look tier ("Clean-up", "Adventure refit", "Hero-forward"). Takes an int or a numeric string.
static func look_tier_name(tier: Variant) -> String:
	return LOOK_TIER_NAMES[clampi(int(tier), 1, LOOK_TIER_NAMES.size()) - 1]


## The first hero level that wears `tier`.
static func look_tier_min_level(tier: int) -> int:
	return int(LOOK_TIER_LEVELS[clampi(tier, 1, LOOK_TIER_LEVELS.size()) - 1])


static func _try(path: String) -> SpriteSet:
	if _cache.has(path):
		return _cache[path]
	var s: SpriteSet = null
	if ResourceLoader.exists(path):
		s = load(path) as SpriteSet
	_cache[path] = s
	return s


## data/visuals/class_looks.json (empty if missing).
static func looks() -> Dictionary:
	if not _looks_loaded:
		_looks_loaded = true
		if FileAccess.file_exists(LOOKS_PATH):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOKS_PATH))
			if d is Dictionary:
				_looks = d
	return _looks


## The look of a class at a tier: {kit, parts {part: ramp}, effect, swing, aura, aura_on}. `like` chains are
## followed, then the tier defaults and the class's own tier entries up to `tier` are laid on top.
static func class_look(class_id: String, tier: int = 1) -> Dictionary:
	var all: Dictionary = looks().get("classes", {})
	var chain: Array = []
	var id := class_id
	while all.has(id) and chain.size() < 6:
		chain.push_front(all[id])
		id = String((all[id] as Dictionary).get("like", ""))
	var out := {"kit": "", "parts": {}, "effect": "none", "swing": "", "aura": "", "aura_on": false}
	var layers: Array = chain.duplicate()
	var defaults: Dictionary = looks().get("tier_defaults", {})
	for t in range(2, clampi(tier, 1, LOOK_TIER_LEVELS.size()) + 1):
		if defaults.has(str(t)):
			layers.append(defaults[str(t)])
		for c in chain:
			var own: Variant = (c as Dictionary).get("tiers", {})
			if own is Dictionary and (own as Dictionary).has(str(t)):
				layers.append(own[str(t)])
	for l in layers:
		var ld: Dictionary = l
		for k in ld:
			if k == "parts":
				(out["parts"] as Dictionary).merge(ld[k], true)
			elif k != "like" and k != "tiers":
				out[k] = ld[k]
	return out


static func _ramp_pick(ramp: Array, i: int, n: int) -> Color:
	if ramp.is_empty():
		return Color.WHITE
	if n <= 1:
		return Color(String(ramp[ramp.size() / 2]))
	return Color(String(ramp[clampi(int(round(float(i) * float(ramp.size() - 1) / float(n - 1))), 0, ramp.size() - 1)]))


## The colour swaps for a sprite set wearing a class at a tier, plus the race tint on its skin colours.
## Returns [from: PackedColorArray, to: PackedColorArray, skin_tinted: bool].
static func swaps(set_id: String, class_id: String, tier: int = 1, tint: Color = Color.WHITE, tint_strength: float = 0.0) -> Array:
	var from := PackedColorArray()
	var to := PackedColorArray()
	var skin_done := false
	var sd: Variant = (looks().get("sets", {}) as Dictionary).get(set_id)
	if not (sd is Dictionary):
		return [from, to, false]
	var ramps: Dictionary = looks().get("ramps", {})
	var parts: Dictionary = (sd as Dictionary).get("parts", {})
	var want: Dictionary = class_look(class_id, tier)["parts"]
	for part in want:
		var src: Variant = parts.get(part)
		var ramp: Variant = ramps.get(String(want[part]))
		if not (src is Array) or not (ramp is Array):
			continue
		for i in (src as Array).size():
			var c := _ramp_pick(ramp, i, (src as Array).size())
			if from.size() < MAX_SWAPS and not Color(String(src[i])).is_equal_approx(c):
				from.append(Color(String(src[i])))
				to.append(c)
	var skin: Variant = (sd as Dictionary).get("skin")
	if tint_strength > 0.0 and skin is Array and not (skin as Array).is_empty():
		skin_done = true
		for h in (skin as Array):
			if from.size() >= MAX_SWAPS:
				break
			var c := Color(String(h))
			var lum := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			var t := Color(clampf(lum * 1.45 * tint.r + 0.05, 0.0, 1.0), clampf(lum * 1.45 * tint.g + 0.05, 0.0, 1.0), clampf(lum * 1.45 * tint.b + 0.05, 0.0, 1.0))
			from.append(c)
			to.append(c.lerp(t, clampf(tint_strength * 0.8, 0.0, 1.0)))
	return [from, to, skin_done]


## `tier` 0 = no tier asked for (tier 1 colours, no tier-suffixed file lookup).
static func resolve(hero: String, race_id: String = "hunfolk", class_id: String = "", generation: String = GENERATION, tier: int = 0) -> SpriteSet:
	var key := "%s|%s|%s|%s|%d" % [hero, race_id, class_id, generation, tier]
	if _resolved.has(key):
		return _resolved[key]
	# v0.6.3 race sprites: the race's final art wins over the v061 race sheet, class sheets and overlays
	var art := race_art(hero, race_id, class_id, generation)
	if art != null:
		_resolved[key] = art
		return art
	# end v0.6.3 race sprites
	var base := DIR + generation + "_" + hero
	var stems: Array = []
	if class_id != "":
		stems.append(base + "_" + race_id + "_" + class_id)
	# v0.6.2 class weapons: the class's weapon set (v5_<hero>_w_<weapon>, tools/gen_weapon_sets.py) for Hunfolk; a
	# non-Hunfolk race only gets one drawn for it (v5_<hero>_<race>_w_<weapon>), else it keeps its race sheet + kit.
	var wkey := WeaponSets.weapon_for(class_id) if class_id != "" else ""
	if wkey != "":
		if race_id != "" and race_id != "hunfolk":
			stems.append(DIR + WeaponSets.set_stem(generation, hero, wkey, race_id))
		else:
			stems.append(DIR + WeaponSets.set_stem(generation, hero, wkey))
	stems.append(base + "_" + race_id)
	if class_id != "":
		stems.append(base + "_" + class_id)
	stems.append(base)
	# v0.6.1 races: per stem (tier file, then plain), so v5_boy_sagiri beats v5_boy_t2
	var paths: Array = []
	for st in stems:
		if tier > 0:
			paths.append(String(st) + "_t%d.tres" % tier)
		paths.append(String(st) + ".tres")
	for p in paths:
		var s := _try(p)
		if s == null:
			continue
		var out := s
		var rd := RaceClassDB.race(race_id)
		# a set drawn for this race (a baked v0.6.1 race sheet, or Hunfolk's own) is never tinted
		var tinted := (s.race == "" or s.race != race_id) and rd != null and rd.tint_strength > 0.0
		# a sheet drawn for this class (or tier) keeps its own colours
		var own_class := s.class_id != "" and s.class_id == class_id
		var sw: Array = swaps(String(s.id), "" if own_class else class_id, maxi(tier, 1),
			rd.tint if tinted else Color.WHITE, rd.tint_strength if tinted else 0.0)
		if tinted or not (sw[0] as PackedColorArray).is_empty() or tier > 1:
			out = s.duplicate() as SpriteSet
			out.palette_from = sw[0]
			out.palette_to = sw[1]
			out.look_tier = maxi(tier, 1)
			if tinted:
				out.tint = rd.tint
				out.tint_strength = rd.tint_strength
				out.tint_skin_only = bool(sw[2])
		_resolved[key] = out
		return out
	push_warning("HeroVisual: no sprite set for %s/%s/%s" % [generation, hero, race_id])
	return null


## v0.6.3 race sprites: the final art set (SpriteSet.art_final) of a non-Hunfolk race for this hero and class, or
## null (Hunfolk, a race with no v063 sets, a missing file).
static func race_art(hero: String, race_id: String, class_id: String = "", generation: String = GENERATION) -> SpriteSet:
	if race_id == "" or race_id == "hunfolk":
		return null
	var w := WeaponSets.race_weapon(race_id, class_id)
	if w == "":
		return null
	var s := _try(DIR + WeaponSets.set_stem(generation, hero, w, race_id) + ".tres")
	return s if s != null and s.art_final else null


## v0.6.3 race sprites: how much taller (or smaller) than the Hunfolk body this set stands (height_px / 44), for the
## shadow, the arrow / orb launch height and FX origins. 1.0 for every set that is not final race art, so Hunfolk
## and the old sets are untouched.
static func body_scale(s: SpriteSet) -> float:
	if s == null or not s.art_final:
		return 1.0
	return float(s.height_px) / 44.0


## v0.6.3 race sprites: lit_sprite.gdshader parameters for final race art under the Lighting autoload's current mood.
## The shared actor defaults (gain 1.6, boost 2.6, rim 0.8) were tuned for the v5 sheets; on final art they wash the
## sprite out (measured with tools/capture/color_probe.gd: day mean |diff| 27/255 against the sheet, dusk 37). Here
## the key light may add at most ~5% brightness (gain sized from the mood's key), so the ambient and lift carry the
## mood as a tint; shading stays gentle (lit_min 0.8) and point lights are halved. {} without Lighting or a mood.
static func race_lit_params(lt: Node) -> Dictionary:
	if lt == null:
		return {}
	var cur: Variant = lt.get("_cur")
	if not (cur is Dictionary) or not (cur as Dictionary).has("ambient"):
		return {}
	var lift: Vector3 = (cur as Dictionary).get("lift", Vector3.ONE)
	var key: Color = (cur["key_color"] as Color) * float(cur["key_energy"])
	var k := (key.r * lift.x) * 0.299 + (key.g * lift.y) * 0.587 + (key.b * lift.z) * 0.114
	var kk := clampf(0.05 / maxf(k, 0.01), 0.05, 0.4)
	return {"gain": kk / 0.9 * 1.3, "lit_min": 0.9, "bands": 4.0, "rim": 0.45, "boost": 1.8}  # brighter: race art read ghosted beside the Hunfolk hero at dusk


## v0.6.1 races: the ridden sheet (mount + seated rider) for a race, from data/visuals/race_riders.json
## ({mount: {hero: {race: "res://assets/sprites/v061/mounts/<mount>-ride-<hero>-<race>.png"}}}, written by
## tools/gen_race_sets.py from Worker A's manifest "riders"). Returns `fallback` (the Hunfolk rider from
## data/mounts.json) when the race has no entry or its sheet / json is missing. Mount.rider_sheet() calls this.
static func rider_sheet(mount_id: String, hero: String, race_id: String, fallback: String) -> String:
	if not _riders_loaded:
		_riders_loaded = true
		_riders = {}
		if FileAccess.file_exists(RIDERS_PATH):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(RIDERS_PATH))
			if d is Dictionary:
				_riders = d
	var m: Variant = _riders.get(mount_id)
	var h: Variant = (m as Dictionary).get(hero) if m is Dictionary else null
	var path := String((h as Dictionary).get(race_id, "")) if h is Dictionary else ""
	if path == "" or not ResourceLoader.exists(path) or not FileAccess.file_exists(path.get_basename() + ".json"):
		return fallback
	return path


## Apply a set's race tint and class colour swaps to a sprite that uses flash.gdshader.
static func apply_tint(mat: ShaderMaterial, s: SpriteSet) -> void:
	if mat == null or s == null:
		return
	mat.set_shader_parameter(&"recolor", 0.0 if s.tint_skin_only else s.tint_strength)
	mat.set_shader_parameter(&"recolor_color", s.tint)
	var n := mini(mini(s.palette_from.size(), s.palette_to.size()), MAX_SWAPS)
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	from.resize(MAX_SWAPS)
	to.resize(MAX_SWAPS)
	for i in n:
		from[i] = Vector3(s.palette_from[i].r, s.palette_from[i].g, s.palette_from[i].b)
		to[i] = Vector3(s.palette_to[i].r, s.palette_to[i].g, s.palette_to[i].b)
	mat.set_shader_parameter(&"swap_count", n)
	mat.set_shader_parameter(&"swap_from", from)
	mat.set_shader_parameter(&"swap_to", to)
	# v0.6.3 race sprites: final race art is drawn with its sheet colours (no squared texture, see flash.gdshader)
	mat.set_shader_parameter(&"tex_once", 1.0 if s.art_final else 0.0)


## Load a set into an AnimatedSprite2D: frames, native-pixel scale, and (if it has a flash.gdshader material)
## the race tint and class colours.
static func apply_to(spr: AnimatedSprite2D, s: SpriteSet) -> void:
	if spr == null or s == null:
		return
	SheetLoader.apply_to(spr, Array(s.sheets))
	spr.scale = Vector2(s.pixel_scale, s.pixel_scale)
	if spr.material is ShaderMaterial:
		apply_tint(spr.material as ShaderMaterial, s)
