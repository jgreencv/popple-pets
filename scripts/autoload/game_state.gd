extends Node
## Game state autoload ("Game"): chosen hero, party, species database and scene routing.

const WORLD_SCENE := "res://scenes/world/suiren_docks.tscn"
const BATTLE_SCENE := "res://scenes/battle/tactics_battle.tscn"
const TITLE_SCENE := "res://scenes/ui/title.tscn"

## Character sheets (one or more per character, merged by SheetLoader).
## Heroes: v4 production movement sheet (idle / walk / run / roll, 58 px, sprites/v4) + the attack row
## pre-scaled to the same 58 px from the raw art (tools/prescale_sprites.py).
## Trainer: the Phaser lane's 58 px Kaito sheet (popple-pets/app/src/assets/sprites/trainer.png).
const SHEETS := {
	"boy": ["res://assets/sprites/v4/boy.png", "res://assets/sprites/attack/boy-attack.png"],
	"girl": ["res://assets/sprites/v4/girl.png", "res://assets/sprites/attack/girl-attack.png"],
	"trainer": ["res://assets/sprites/phaser-lane/trainer.png"],
}
const HERO_HEIGHT := 58

var hero: String = "boy"
var hero_class: String = "swordsman"
var hero_level: int = 5
var party := Party.new()
var db := SpeciesDB.new()
var rng := RandomNumberGenerator.new()
var flags: PackedStringArray = PackedStringArray()
var world_return_pos: Vector2 = Vector2.ZERO
var has_return_pos := false
var last_battle_won := false
var defeated_wild: Dictionary = {}

var _fade: ColorRect
var _fade_layer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.seed = 7
	db.load_all()
	_new_party()
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.1, 0.07, 0.125, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade)


func _new_party() -> void:
	party = Party.new()
	if db.has(&"foxkit"):
		party.add(Popple.create(db.get_species(&"foxkit"), 5))
	if db.has(&"froggle"):
		party.add(Popple.create(db.get_species(&"froggle"), 5))


func choose_hero(h: String) -> void:
	hero = h
	hero_class = HeroClass.for_hero(h)
	has_return_pos = false
	_new_party()
	Events.hero_chosen.emit(h)


func other_hero() -> String:
	return "girl" if hero == "boy" else "boy"


func hero_stats() -> Stats:
	return HeroClass.base_stats(hero_class).at_level(hero_level)


func goto_scene(path: String) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.25)
	await tw.finished
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade, "color:a", 0.0, 0.3)


func start_battle(encounter_id: StringName, return_pos: Vector2) -> void:
	world_return_pos = return_pos
	has_return_pos = true
	Events.battle_requested.emit(encounter_id)
	goto_scene(BATTLE_SCENE)


func end_battle(won: bool) -> void:
	last_battle_won = won
	party.heal_all()
	Events.battle_finished.emit(won)
	goto_scene(WORLD_SCENE)


## True when running in a browser and the URL has ?touch=1, or on a touchscreen device.
func wants_touch() -> bool:
	if DisplayServer.is_touchscreen_available():
		return true
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		return q != null and String(q).contains("touch=1")
	return false


## URL query helper for web smoke tests (e.g. ?hero=girl&scene=battle).
func url_param(name: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('%s') || ''" % name, true)
	return String(v) if v != null else ""
