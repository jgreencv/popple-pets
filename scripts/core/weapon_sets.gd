class_name WeaponSets
extends RefCounted
## v0.6.2 class weapons: which weapon a class carries, which action kit that weapon fights with, and which ClassKit
## overlay layers are the carried weapon (hidden when the hero wears a weapon set that draws the weapon itself).
##
## Data: data/visuals/class_weapons.json (written by tools/gen_weapon_sets.py from the class .tres `weapon` fields,
## a branch table and assets/sprites/v062/manifest.json):
##   classes {class id: weapon key}   sword | spear | bow | staff | knife; a class not listed = today's behaviour
##   kits    {weapon key: data/action_kits.json key}
##   kit_weapon_layers {ClassKit kit id: {hero: [match, ...]}}   a layer is the carried weapon when every field of
##           one match equals the layer's field (tier, follow, front, held ...)
##   sets    {hero: {weapon: {status, source}}}   informational: what the generator built
## The sprite sets themselves are data/visuals/v5_<hero>_w_<weapon>.tres (HeroVisual.resolve picks them up).
## Pure data, no nodes; WeaponState (scripts/actors/weapon_state.gd) does the live part.

const PATH := "res://data/visuals/class_weapons.json"

static var _data: Dictionary = {}
static var _loaded := false


static func data() -> Dictionary:
	if not _loaded:
		_loaded = true
		_data = {}
		if FileAccess.file_exists(PATH):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
			if d is Dictionary:
				_data = d
	return _data


## The weapon key a class fights with ("" = no weapon set for it: today's look and attack).
static func weapon_for(class_id: String) -> String:
	return String((data().get("classes", {}) as Dictionary).get(class_id, ""))


## The data/action_kits.json key a weapon's chain lives under ("" = none).
static func kit_key(weapon: String) -> String:
	return String((data().get("kits", {}) as Dictionary).get(weapon, ""))


## The action kit of a weapon (data/action_kits.json), or {} when it has none.
static func kit(weapon: String) -> Dictionary:
	var k := kit_key(weapon)
	if k == "":
		return {}
	var d: Variant = ActionKit.data().get(k)
	return d if d is Dictionary else {}


## True when a weapon's kit keeps the old orb attack (Light Bearer: the girl's cast / throw orb, unchanged).
static func orb_style(weapon: String) -> bool:
	return String(kit(weapon).get("style", "")) == "orb"


## True for a v0.6.2 weapon chain (a "style" kit or one with weapon steps "w"); the v0.6 kits have neither.
static func is_weapon_kit(k: Dictionary) -> bool:
	if k.has("style"):
		return true
	for s in k.get("steps", []):
		if s is Dictionary and (s as Dictionary).has("w"):
			return true
	return false


## The sprite-set file stem for a hero's weapon set: v5_<hero>_w_<weapon> (Hunfolk) or v5_<hero>_<race>_w_<weapon>.
static func set_stem(generation: String, hero: String, weapon: String, race: String = "hunfolk") -> String:
	if race == "" or race == "hunfolk":
		return "%s_%s_w_%s" % [generation, hero, weapon]
	return "%s_%s_%s_w_%s" % [generation, hero, race, weapon]


## v0.6.3 race sprites: the weapon of the race's final art set (assets/sprites/v063) a hero of this race and class
## wears: the class's own weapon when the race has a set for it, else the race's default (Sagiri: sword unless bow /
## spear; Rillkin knife; Iwabe and Yomayu staff), so an old branch class (tinker, archer, tender ...) still gets the
## race's art. "" = the race has no v063 sets (Hunfolk, or none built): the old lookup.
static func race_weapon(race: String, class_id: String) -> String:
	var rw: Variant = (data().get("race_weapons", {}) as Dictionary).get(race)
	if not (rw is Dictionary):
		return ""
	var have: Array = (rw as Dictionary).get("weapons", [])
	var w := weapon_for(class_id) if class_id != "" else ""
	if w != "" and have.has(w):
		return w
	return String((rw as Dictionary).get("default", have[0] if not have.is_empty() else ""))


## True if a ClassKit layer entry (class_kits.json) is the carried weapon of `kit_id` for `hero`.
static func is_weapon_layer(kit_id: String, hero: String, e: Dictionary) -> bool:
	var per: Variant = (data().get("kit_weapon_layers", {}) as Dictionary).get(kit_id)
	if not (per is Dictionary):
		return false
	var rules: Variant = (per as Dictionary).get(hero, (per as Dictionary).get("any", []))
	if not (rules is Array):
		return false
	for r in rules:
		if not (r is Dictionary):
			continue
		var all := true
		for k in (r as Dictionary):
			if str(e.get(k)) != str(r[k]):
				all = false
				break
		if all:
			return true
	return false
