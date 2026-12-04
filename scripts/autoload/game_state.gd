extends Node
## Game state autoload ("Game"): the run (hero, levels, party, bag, knowledge, Essence, flags), scene routing
## with a fade, autosave and the JSON save file in user://.

const TITLE_SCENE := "res://scenes/ui/title.tscn"
const INTRO_SCENE := "res://scenes/ui/intro.tscn"
const WORLD_SCENE := "res://scenes/world/suiren_docks.tscn"
const ENTRANCE_SCENE := "res://scenes/battle/dojo_entrance.tscn"
const BATTLE_SCENE := "res://scenes/battle/tactics_battle.tscn"
const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2

## Character sheets (merged by SheetLoader). Heroes: v4 production sheets re-sliced to 44 px (v4.1 hero test,
## sprites/v4/hero44) with the v0.2 8-direction attack rows in the same sheet (tools/slice4.py).
## Trainer Kaito and Tsurupip: the Phaser lane's 44 px sheets (app/src/assets/sprites).
const SHEETS := {
	"boy": ["res://assets/sprites/hero44/boy.png"],
	"girl": ["res://assets/sprites/hero44/girl.png"],
	"trainer": ["res://assets/sprites/phaser-lane/trainer.png"],
	"crane": ["res://assets/sprites/phaser-lane/crane.png"],
}
const HERO_HEIGHT := 44
const HERO_NAMES := {"boy": "Ren", "girl": "Mika"}  ## placeholder names [TBD: Jerome]

var hero: String = "boy"
var hero_class: String = "swordsman"
var hero_level: int = 5
var hero_xp: int = 0
var hero_hp: int = -1  ## -1 = full
var party := Party.new()
var bag := Bag.new()
var db := SpeciesDB.new()
var rng := RandomNumberGenerator.new()
var flags: PackedStringArray = PackedStringArray()
var equipped: Array[StringName] = []  ## 3 skill ids, Q / E / F
var knowledge := Contract.Knowledge.new()
var exploration := Contract.Exploration.new()
var essence: float = Contract.ESSENCE["start"]
var dojos_beaten: PackedStringArray = PackedStringArray()
var contracted: PackedStringArray = PackedStringArray()
var seen_species: PackedStringArray = PackedStringArray()
var calmed := 0
var play_time := 0.0
var region_time := 0.0
var world_pos: Vector2 = Vector2.ZERO
var has_world_pos := false
var current_scene := ""
## Dojo: the Popples picked for the floor (uids, up to 6), and the last result for the world toast.
var battle_pick: Array[int] = []
var last_battle_won := false
var returning_from_battle := false
var url_spawn_used := false  ## the ?spawn= test hook applies to the first world load only
## Level-ups waiting to be shown: [{name, from, to, gains:{}}]
var pending_levelups: Array = []
## Banner Shout: Popples' attack multiplier and how long it lasts (field).
var pet_buff := 1.0
var pet_buff_t := 0.0

var _fade: ColorRect
var _fade_layer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	db.load_all()
	SkillDB.load_all()
	reset_run()
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.1, 0.07, 0.125, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	play_time += delta
	pet_buff_t = maxf(0.0, pet_buff_t - delta)
	if pet_buff_t <= 0.0:
		pet_buff = 1.0


## A fresh run with the current hero: starters fox kit + Froggle (bond 60), 3 Healing Tea, default skills.
func reset_run() -> void:
	hero_class = HeroClass.for_hero(hero)
	hero_level = 5
	hero_xp = 0
	hero_hp = -1
	party = Party.new()
	for id in [&"foxkit", &"froggle"]:
		if db.has(id):
			var p := Popple.create(db.get_species(id), 5)
			p.bond = Contract.BOND["starter"]
			party.add(p)
	bag = Bag.new()
	flags = PackedStringArray()
	knowledge = Contract.Knowledge.new()
	exploration = Contract.Exploration.new()
	essence = Contract.ESSENCE["start"]
	dojos_beaten = PackedStringArray()
	contracted = PackedStringArray()
	seen_species = PackedStringArray(["foxkit", "froggle"])
	calmed = 0
	play_time = 0.0
	region_time = 0.0
	has_world_pos = false
	returning_from_battle = false
	pending_levelups.clear()
	battle_pick.clear()
	pet_buff = 1.0
	pet_buff_t = 0.0
	equipped = default_loadout()


func default_loadout() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in SkillDB.DEFAULT_LOADOUT.get(hero_class, []):
		out.append(id)
	return out


func choose_hero(h: String) -> void:
	hero = h
	reset_run()
	Events.hero_chosen.emit(h)


func hero_name() -> String:
	return String(HERO_NAMES.get(hero, hero.capitalize()))


func other_hero() -> String:
	return "girl" if hero == "boy" else "boy"


func hero_stats() -> Stats:
	return HeroClass.base_stats(hero_class).at_level(hero_level)


func hero_max_hp() -> int:
	return hero_stats().hp


func skill(slot: int) -> SkillData:
	if slot < 0 or slot >= equipped.size():
		return null
	return SkillDB.get_skill(equipped[slot])


func add_essence(n: float) -> void:
	essence = clampf(essence + n, 0.0, Contract.ESSENCE["max"])


## Hero XP. Queues a level-up card. Returns levels gained.
func award_hero_xp(amount: int) -> int:
	var from := hero_level
	var r := Progression.add_xp(hero_level, hero_xp, amount)
	hero_level = r["level"]
	hero_xp = r["xp"]
	if r["gained"] > 0:
		hero_hp = -1
		pending_levelups.append({"name": hero_name(), "from": from, "to": hero_level,
			"gains": Progression.gains(HeroClass.base_stats(hero_class), from, hero_level), "hero": true})
	return r["gained"]


func award_popple_xp(p: Popple, amount: int) -> int:
	var from := p.level
	var g := p.add_xp(amount)
	if g > 0:
		pending_levelups.append({"name": p.display_name(), "from": from, "to": p.level,
			"gains": Progression.gains(p.species.base_stats, from, p.level), "hero": false})
	return g


## Per-tick bond and Essence (SYSTEMS.md 5-6): Popples out gain bond and feed Essence, the rest drift.
func tick_bond(dt: float) -> void:
	var out := party.team
	add_essence(Contract.ESSENCE["per_popple_per_sec"] * out.size() * dt)
	for p in party.members:
		p.add_bond((Contract.BOND["out_per_sec"] if out.has(p) else Contract.BOND["bench_per_sec"]) * dt)
	region_time += dt


func mark_seen(species: String) -> void:
	if not seen_species.has(species):
		seen_species.append(species)


# ---------- scene routing ----------

func goto_scene(path: String, autosave := true) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.25)
	await tw.finished
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	current_scene = path
	print("[popple] scene ", path.get_file().get_basename())
	await get_tree().process_frame
	if autosave and (path == WORLD_SCENE or path == ENTRANCE_SCENE):
		save_game()
	var tw2 := create_tween()
	tw2.tween_property(_fade, "color:a", 0.0, 0.3)


func new_game() -> void:
	reset_run()
	goto_scene(INTRO_SCENE, false)


func start_battle(encounter_id: StringName, return_pos: Vector2) -> void:
	world_pos = return_pos
	has_world_pos = true
	Events.battle_requested.emit(encounter_id)
	goto_scene(ENTRANCE_SCENE)


func end_battle(won: bool) -> void:
	last_battle_won = won
	returning_from_battle = true
	for p in party.members:
		p.hp = maxi(1, p.hp)
	if not won:
		party.heal_all()
	Events.battle_finished.emit(won)
	print("[popple] battle_end won=%s" % won)
	goto_scene(WORLD_SCENE)  # autosaves


# ---------- save / load ----------

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func to_dict() -> Dictionary:
	var members: Array = []
	for p in party.members:
		members.append(p.to_dict())
	var harvest: Array = []
	for p in party.harvest:
		harvest.append(p.to_dict())
	var eq: Array = []
	for e in equipped:
		eq.append(String(e))
	return {
		"version": SAVE_VERSION, "saved_at": Time.get_datetime_string_from_system(),
		"scene": current_scene if current_scene != "" else WORLD_SCENE,
		"pos": [world_pos.x, world_pos.y], "has_pos": has_world_pos,
		"hero": hero, "hero_level": hero_level, "hero_xp": hero_xp, "hero_hp": hero_hp,
		"party": members, "harvest": harvest, "bag": bag.to_dict(), "flags": Array(flags),
		"equipped": eq, "knowledge": knowledge.value.duplicate(),
		"explored": Marshalls.raw_to_base64(exploration.visited) if not exploration.visited.is_empty() else "", "essence": essence,
		"dojos": Array(dojos_beaten), "contracted": Array(contracted), "seen": Array(seen_species),
		"calmed": calmed, "play_time": play_time, "region_time": region_time,
	}


func from_dict(d: Dictionary) -> void:
	hero = String(d.get("hero", "boy"))
	reset_run()
	hero_level = int(d.get("hero_level", 5))
	hero_xp = int(d.get("hero_xp", 0))
	hero_hp = int(d.get("hero_hp", -1))
	party = Party.new()
	for pd in d.get("party", []):
		var p := Popple.from_dict(pd, db)
		if p:
			party.members.append(p)
	for pd in d.get("harvest", []):
		var p := Popple.from_dict(pd, db)
		if p:
			party.harvest.append(p)
	bag = Bag.from_dict(d.get("bag", {}))
	flags = PackedStringArray(d.get("flags", []))
	var eq: Array[StringName] = []
	for e in d.get("equipped", []):
		if SkillDB.get_skill(StringName(e)) != null:
			eq.append(StringName(e))
	equipped = eq if eq.size() == 3 else default_loadout()
	knowledge = Contract.Knowledge.new()
	var kv: Dictionary = d.get("knowledge", {})
	for k in kv:
		knowledge.value[String(k)] = int(kv[k])
	exploration = Contract.Exploration.new()
	exploration.visited = Marshalls.base64_to_raw(String(d.get("explored", "")))
	essence = float(d.get("essence", Contract.ESSENCE["start"]))
	dojos_beaten = PackedStringArray(d.get("dojos", []))
	contracted = PackedStringArray(d.get("contracted", []))
	seen_species = PackedStringArray(d.get("seen", ["foxkit", "froggle"]))
	calmed = int(d.get("calmed", 0))
	play_time = float(d.get("play_time", 0.0))
	region_time = float(d.get("region_time", 0.0))
	var pos: Array = d.get("pos", [0, 0])
	world_pos = Vector2(float(pos[0]), float(pos[1]))
	has_world_pos = bool(d.get("has_pos", false))
	current_scene = WORLD_SCENE


## Writes the save. `pos` comes from the world (the hero's feet) when called there.
func save_game() -> bool:
	var w := get_tree().current_scene
	if w != null and w.has_method(&"save_snapshot"):
		w.call(&"save_snapshot")
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	Events.saved.emit()
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not d is Dictionary:
		return false
	from_dict(d)
	returning_from_battle = false
	print("[popple] loaded save: %s Lv %d, %d Popples" % [hero, hero_level, party.members.size()])
	goto_scene(WORLD_SCENE, false)
	return true


# ---------- platform helpers ----------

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
