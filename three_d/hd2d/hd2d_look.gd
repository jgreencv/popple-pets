class_name HD2DLook
extends RefCounted
## The player's look and who they are, from the HD-2D character creator: name, race, class path, skin, hairstyle and
## hair colour, eyes and eye colour. `apply` puts it on a hero sprite (the recolour mask and hairstyle overlay from
## tools/hd2d/make_hero_looks.py). Eyes show on the portrait (HD2DPortrait); at 30 px the eyes are one pixel.

const SHEET_DIR := "res://assets/sprites/hd2d/"
const LOOKS := "res://assets/sprites/hd2d/hero-looks.json"

const RACES := ["hunfolk", "sagiri", "rillkin", "iwabe", "yomayu"]
## Paths: ids are the game's (RaceClassDB.PATH_ORDER). "Warrior" is Jerome's Dec 17 word for the sword path.
const PATHS := ["sword_master", "light_bearer", "beast_tamer"]
const PATH_NAMES := {"sword_master": "Warrior", "light_bearer": "Light Bearer", "beast_tamer": "Beast Tamer"}
const PATH_LINES := {
	"sword_master": "Blade, spear or bow. Close arcs and lunges.",
	"light_bearer": "Carries light: wards, heals and bright bursts.",
	"beast_tamer": "Fights beside the Popples; more of them, stronger.",
}
const PATH_COLORS := {"sword_master": Color("b5473a"), "light_bearer": Color("e8d9a8"), "beast_tamer": Color("4f8a4a")}
## Skin tones. Hunfolk start warm black/tan (Jerome, Dec 19: "black/tan", the colour of a sun-warmed island people);
## HUNFOLK_SKIN is the default and every tone stays open in the creator.
const SKINS := [Color("f6d3b3"), Color("ebb892"), Color("d39a6c"), Color("a86a44"), Color("8a5a3c"), Color("5e3a26"), Color("3f2619")]
const HUNFOLK_SKIN := 3
const HAIR_COLORS := [Color("824d2f"), Color("2a1d1a"), Color("e8c56b"), Color("d8d4cc"), Color("c2432f"),
	Color("3b6fd1"), Color("5fae6a"), Color("e58fb6"), Color("8f62c9"), Color("f07c2c")]
const HAIR_COLOR_NAMES := ["Chestnut", "Ink", "Gold", "Silver", "Ember", "Lake blue", "Moss", "Blossom", "Dusk", "Lantern"]
const EYES := ["Round", "Bright", "Sharp", "Sleepy", "Kind", "Smiling"]
const EYE_COLORS := [Color("3a2a22"), Color("2f6fb5"), Color("3d8a4f"), Color("c08a2e"), Color("8a4fc0"), Color("c0453a")]
const EYE_COLOR_NAMES := ["Brown", "Blue", "Green", "Amber", "Violet", "Red"]

var name := "Sora"  ## the boy hero's default (Jerome, Dec 19); Zeke is an NPC
var hero := "sora"  ## Sora or Mika, the two heroes you pick between at the start (Jerome, Dec 24)
var race := "hunfolk"
var path := "sword_master"
var skin := HUNFOLK_SKIN
var hair := 0
var hair_color := 0
var eyes := 0
var eye_color := 0

static var _meta: Dictionary = {}


static func meta() -> Dictionary:
	if _meta.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOKS))
		_meta = d if d is Dictionary else {"styles": [{"name": "Tousled", "texture": ""}]}
	return _meta


static func style_names() -> PackedStringArray:
	var out := PackedStringArray()
	for s: Dictionary in meta().get("styles", []):
		out.append(String(s["name"]))
	return out


static func race_name(id: String) -> String:
	var r: Resource = load("res://data/races/%s.tres" % id) if ResourceLoader.exists("res://data/races/%s.tres" % id) else null
	return String(r.get("display_name")) if r else id.capitalize()


static func race_line(id: String) -> String:
	var r: Resource = load("res://data/races/%s.tres" % id) if ResourceLoader.exists("res://data/races/%s.tres" % id) else null
	return String(r.get("one_line")) if r else ""


## Puts the look on a hero sprite: recolours drawn hair and skin, adds the hairstyle overlay.
func apply(sprite: PixelSprite3D) -> void:
	var m := meta()
	var base := sprite.tex.resource_path.get_basename()
	var mask_path := base + "-look.png"
	if not ResourceLoader.exists(mask_path):
		return
	sprite.mat.set_shader_parameter(&"has_look", true)
	sprite.mat.set_shader_parameter(&"look_tex", load(mask_path))
	sprite.mat.set_shader_parameter(&"hair_color", HAIR_COLORS[hair_color % HAIR_COLORS.size()])
	sprite.mat.set_shader_parameter(&"skin_color", SKINS[skin % SKINS.size()])
	sprite.mat.set_shader_parameter(&"hair_ref", float(m.get("hair_ref", 0.35)))
	sprite.mat.set_shader_parameter(&"skin_ref", float(m.get("skin_ref", 0.77)))
	sprite.mat.set_shader_parameter(&"hair_mid", float(m.get("hair_level_mid", 0.62)))
	var styles: Array = m.get("styles", [])
	var tex := String(styles[hair % styles.size()].get("texture", "")) if not styles.is_empty() else ""
	var hp := SHEET_DIR + tex
	if tex != "" and ResourceLoader.exists(hp):
		sprite.mat.set_shader_parameter(&"has_hair", true)
		sprite.mat.set_shader_parameter(&"hair_tex", load(hp))
	else:
		sprite.mat.set_shader_parameter(&"has_hair", false)


## Head gear on the sprite (an item's `look`, such as the Make Believe crown), or none with "".
static func apply_head(sprite: PixelSprite3D, look_id: String) -> void:
	sprite.set_meta("head_look", look_id)  # a class sheet swapped in later seats the same crown (PP-S123)
	var path := ""
	for g: Dictionary in meta().get("headgear", []):
		if String(g["id"]) == look_id:
			path = SHEET_DIR + String(g["texture"])
	if look_id != "" and sprite.sheet.has("set"):  # the Dec 23 set: its own crown, seated on each frame (PP-S76)
		path = sprite.sheet_path.get_basename() + "-head-" + look_id + ".png"
	if path != "" and ResourceLoader.exists(path):
		sprite.mat.set_shader_parameter(&"has_head", true)
		sprite.mat.set_shader_parameter(&"head_tex", load(path))
	else:
		sprite.mat.set_shader_parameter(&"has_head", false)


func to_dict() -> Dictionary:
	return {"name": name, "hero": hero, "race": race, "path": path, "skin": skin, "hair": hair, "hair_color": hair_color,
		"eyes": eyes, "eye_color": eye_color}


## The world sheet of the hero you picked.
static func sheet_of(hero_id: String) -> String:
	if not HD2DSprites.on:
		return "res://assets/sprites/hd2d/hero-boy.json"
	return HD2DSprites.sheet("girl" if hero_id == "mika" else "boy")


## The world and fight sheet of the hero with a class's weapon (the Dec 24 class sets, PP-S123), or the plain hero
## sheet where that class has none. `path` is a look path (sword_master, light_bearer, beast_tamer) or a fight kit.
static func class_sheet(hero_id: String, path: String) -> String:
	var base := sheet_of(hero_id)
	if not HD2DSprites.on or path == "":
		return base
	var kit := "warrior" if path == "sword_master" else path
	var p := HD2DSprites.sheet(("girl" if hero_id == "mika" else "boy") + "-" + kit)
	return p if FileAccess.file_exists(p) else base


## The hero in school clothes, for everything before the crossing (Jerome, Dec 24 review), or the plain sheet while
## that art is not painted (classes/CLASS-SETS.md has the price).
static func school_sheet(hero_id: String) -> String:
	var p := HD2DSprites.sheet(("girl" if hero_id == "mika" else "boy") + "-school") if HD2DSprites.on else ""
	return p if p != "" and FileAccess.file_exists(p) else sheet_of(hero_id)


static func from_dict(d: Dictionary) -> HD2DLook:
	var l := HD2DLook.new()
	l.name = String(d.get("name", l.name)).strip_edges().left(12)
	if l.name == "":
		l.name = "Sora"
	l.hero = String(d.get("hero", "mika" if l.name.to_lower() == "mika" else "sora"))
	if l.hero != "mika":
		l.hero = "sora"
	l.race = String(d.get("race", l.race)) if RACES.has(String(d.get("race", ""))) else l.race
	l.path = String(d.get("path", l.path)) if PATHS.has(String(d.get("path", ""))) else l.path
	l.skin = clampi(int(d.get("skin", l.skin)), 0, SKINS.size() - 1)
	l.hair = clampi(int(d.get("hair", l.hair)), 0, maxi(0, style_names().size() - 1))
	l.hair_color = clampi(int(d.get("hair_color", l.hair_color)), 0, HAIR_COLORS.size() - 1)
	l.eyes = clampi(int(d.get("eyes", l.eyes)), 0, EYES.size() - 1)
	l.eye_color = clampi(int(d.get("eye_color", l.eye_color)), 0, EYE_COLORS.size() - 1)
	return l
