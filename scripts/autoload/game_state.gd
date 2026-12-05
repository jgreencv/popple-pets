extends Node
## Game state autoload ("Game"): the run (hero, levels, party, bag, knowledge, Essence, flags), scene routing
## with a fade, autosave and the JSON save file in user://.

const TITLE_SCENE := "res://scenes/ui/title.tscn"
const INTRO_SCENE := "res://scenes/ui/intro.tscn"
const WORLD_SCENE := "res://scenes/world/suiren_docks.tscn"
const ENTRANCE_SCENE := "res://scenes/battle/dojo_entrance.tscn"
const BATTLE_SCENE := "res://scenes/battle/tactics_battle.tscn"
const DREAM_SCENE := "res://scenes/dream/pale_keep.tscn"
const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 6  ## v6 (v0.5): Pale Keep visits seen (dream_seen). v5 (v0.4b): class path. v4 (v0.4): loadouts, skill evolution, mounts. v3 (v0.3): race, class, gear. Older saves load with defaults.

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
var race: String = "hunfolk"
var hero_class: String = "swordsman"
var gear: GearSet  ## the equipped Resonance Gear set
var gear_bag: Array[GearSet] = []  ## sets you carry (drops); switching feeds the old set into the new one
var weather := ""  ## Rain Dance
var weather_t := 0.0
var focus_mult := 1.0  ## Still Water: the next hit's power multiplier
var no_refuse_t := 0.0  ## Treat Toss / Koi Banner / Banner Plant: Popples never refuse while > 0
var _harvest_t := 0.0
var hero_level: int = 5
var hero_xp: int = 0
var hero_hp: int = -1  ## -1 = full
var party := Party.new()
var bag := Bag.new()
var db := SpeciesDB.new()
var rng := RandomNumberGenerator.new()
var flags: PackedStringArray = PackedStringArray()
## v0.4: two saved loadouts of 3 skill ids (Q / E / F); `equipped` is the active one. Skill evolution in skill_progress.
var loadouts := Loadouts.make([])
var skill_progress := SkillProgress.new()
var equipped: Array[StringName]:
	get:
		return loadouts.current()
	set(v):
		loadouts.sets[loadouts.active] = v
var skill_buff := 1.0  ## Evasive Cast combo: hero damage multiplier while skill_buff_t > 0
var skill_buff_t := 0.0
var combo_mult := 1.0  ## Finisher combo: the skill cast right now hits this much harder
var knowledge := Contract.Knowledge.new()
var exploration := Contract.Exploration.new()
var essence: float = Contract.ESSENCE["start"]
var dojos_beaten: PackedStringArray = PackedStringArray()
## v0.5 Pale Keep: dream visits already shown, and the one queued for the next return to the world.
var dream_seen: PackedStringArray = PackedStringArray()
var dream_pending := ""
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
var tamer := TamerStacks.new()  ## v0.4b Beast Tamer Bond Stack on the Popples
var pet_buff_t := 0.0

var _fade: ColorRect
var _fade_layer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().size_changed.connect(_fit_window)
	_fit_window()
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
	tamer.tick(delta)
	if pet_buff_t <= 0.0:
		pet_buff = 1.0
	no_refuse_t = maxf(0.0, no_refuse_t - delta)
	skill_buff_t = maxf(0.0, skill_buff_t - delta)
	if skill_buff_t <= 0.0:
		skill_buff = 1.0
	weather_t = maxf(0.0, weather_t - delta)
	gate_cooldown = maxf(0.0, gate_cooldown - delta)
	if weather_t <= 0.0:
		weather = ""
	# Harvest tick: worker Popples (the first N in the Harvest list) feed Resonance of their element
	_harvest_t += delta
	if _harvest_t >= RES["harvest_every"]:
		_harvest_t = 0.0
		var slots := PoppleAffinity.harvest_slots(race_data())
		for i in mini(slots, party.harvest.size()):
			add_resonance(PoppleAffinity.primary_element(party.harvest[i].species), RES["harvest_tick"], "harvest")
	_harvest_notify()


## A fresh run with the current hero: starters fox kit + Froggle (bond 60), 3 Healing Tea, default skills.
## v0.3 base is 960x540 (stretch scale 2, world units unchanged). Integer scaling would crop a window
## smaller than that, so below 960x540 the stretch goes fractional (still nearest-filtered) instead.
func _fit_window() -> void:
	var w := get_window()
	var small := w.size.x < 960 or w.size.y < 540
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL if small else Window.CONTENT_SCALE_STRETCH_INTEGER


func reset_run() -> void:
	if RaceClassDB.race(race) == null:
		race = "hunfolk"
	if RaceClassDB.cls(hero_class) == null or not ClassRules.can_take(race_data(), hero_class):
		hero_class = default_class(hero, race)
	gear = GearSet.starter(class_data())
	gear_bag.clear()
	weather = ""
	weather_t = 0.0
	focus_mult = 1.0
	no_refuse_t = 0.0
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
	dream_seen = PackedStringArray()
	dream_pending = ""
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
	tamer = TamerStacks.new()
	skill_progress = SkillProgress.new()
	loadouts = Loadouts.make(default_loadout())
	skill_buff = 1.0
	skill_buff_t = 0.0
	reset_mounts()
	harvest_state = HarvestRules.State.new()
	_v06_reset()  # v0.6 environment


func default_loadout() -> Array[StringName]:
	return SkillDB.default_loadout(hero_class)


## v0.2 behaviour (boy = Swordsman, girl = Wizard) for Hunfolk; other races start as their doc start class.
func default_class(h: String, r: String) -> String:
	if r == "hunfolk":
		return HeroClass.for_hero(h)
	var rd := RaceClassDB.race(r)
	if rd and not rd.start_classes.is_empty():
		return rd.start_classes[0]
	var valid := ClassRules.valid_classes(rd)
	return valid[0] if not valid.is_empty() else "swordsman"


## Quick start (test hooks, v0.2 callers): Hunfolk with the hero's v0.2 class.
func choose_hero(h: String) -> void:
	create_character(h, "hunfolk", HeroClass.for_hero(h))


## Character creation (after the intro): boy or girl, race, starting class. Starts a fresh run.
func create_character(h: String, r: String, c: String) -> void:
	hero = h
	race = r if RaceClassDB.race(r) != null else "hunfolk"
	hero_class = c
	reset_run()
	print("[popple] created %s %s %s" % [hero, race, hero_class])
	Events.hero_chosen.emit(h)


## v0.4b: the starting path the hero's class sits under (sword_master | light_bearer | beast_tamer).
func path_id() -> String:
	return RaceClassDB.path_of(hero_class)


func race_data() -> RaceData:
	return RaceClassDB.race(race)


func class_data() -> ClassData:
	return RaceClassDB.cls(hero_class)


func class_name_str() -> String:
	return RaceClassDB.class_name_of(hero_class)


func race_name() -> String:
	var rd := race_data()
	return rd.display_name if rd else race.capitalize()


## The hero's sprite set (HeroVisual seam): sheets picked by hero, race and class.
func hero_visual(h: String = "") -> SpriteSet:
	return HeroVisual.resolve(h if h != "" else hero, race, hero_class)


func hero_sheets(h: String = "") -> Array:
	var sv := hero_visual(h)
	return Array(sv.sheets) if sv else SHEETS.get(h if h != "" else hero, SHEETS["boy"])


func hero_height() -> int:
	var sv := hero_visual()
	return sv.height_px if sv else HERO_HEIGHT


# ---------- v0.4 mounts ----------

## Test build: a new run owns Akarima (ride) and Whalesy (swim); Kazetsuru (fly) is unlocked for testing only.
const TEST_MOUNTS := true
var stable: Array[Popple] = []  ## owned mount Popples (not in the party; summoned with M)
var test_mounts: PackedStringArray = PackedStringArray()  ## mount ids unlocked for testing only


func reset_mounts() -> void:
	stable.clear()
	test_mounts = PackedStringArray()
	if not TEST_MOUNTS:
		return
	var ts: Dictionary = MountRules.data().get("test_save", {})
	for id in ts.get("owned", []) + ts.get("test_only", []):
		if db.has(StringName(id)):
			var p := Popple.create(db.get_species(StringName(id)), 20)
			p.bond = Contract.BOND["starter"]
			stable.append(p)
	test_mounts = PackedStringArray(ts.get("test_only", []))


func owned_mounts() -> Array:
	return stable.map(func(p: Popple) -> String: return String(p.species.id))


func mount_popple(id: String) -> Popple:
	for p in stable:
		if String(p.species.id) == id:
			return p
	return null


func mounts_to_save() -> Dictionary:
	return {"stable": stable.map(func(p: Popple) -> Dictionary: return p.to_dict()), "test_only": Array(test_mounts)}


func mounts_from_save(d: Dictionary) -> void:
	if not d.has("stable"):
		return  # pre-v0.4 save: keep the test-save mounts reset_run() gave
	stable.clear()
	for pd in d["stable"]:
		var p := Popple.from_dict(pd, db)
		if p:
			stable.append(p)
	test_mounts = PackedStringArray(d.get("test_only", []))
	if TEST_MOUNTS:  # v0.5 lane C: a save from before a mount existed still gets every test mount
		for id in MountRules.missing_test_mounts(owned_mounts()):
			if db.has(StringName(id)):
				var p := Popple.create(db.get_species(StringName(id)), 20)
				p.bond = Contract.BOND["starter"]
				stable.append(p)
				if (MountRules.data().get("test_save", {}).get("test_only", []) as Array).has(id) and not test_mounts.has(id):
					test_mounts.append(id)


# ---------- v0.5 lane C: Popple evolution ----------

## Test build: Scroll > Bond offers "Test: ready an evolution" and F8 does the same (no art needed for the line).
const TEST_EVOLVE := true
var _evo_told: Dictionary = {}  ## uid -> true once "can evolve" was toasted (not saved)


## Party Popples that can evolve right now (the next form has data).
func evolve_ready() -> Array[Popple]:
	var out: Array[Popple] = []
	for p in party.members:
		if p.evolve_target(db) != null:
			out.append(p)
	return out


## Evolve a Popple in place. Returns {ok, from: PoppleSpecies, to: PoppleSpecies}; the animation draws from it.
func evolve_popple(p: Popple) -> Dictionary:
	var from := p.species
	var to := p.evolve_target(db)
	if to == null or not p.evolve(db):
		return {"ok": false}
	_evo_told.erase(p.uid)
	if not seen_species.has(String(to.id)):
		seen_species.append(String(to.id))
	Events.popple_evolved.emit(p.uid, from.id, to.id)
	print("[popple] evolved %s -> %s" % [from.id, to.id])
	return {"ok": true, "from": from, "to": to}


## Toast once per Popple when it becomes ready (checked by the world every second).
func announce_evolutions() -> void:
	for p in evolve_ready():
		if not _evo_told.has(p.uid):
			_evo_told[p.uid] = true
			Events.toast.emit("%s can evolve! Scroll > Bond" % p.display_name())


## Test option: the first party Popple with a next form gets the level, bond and flags it needs. Returns it or null.
func test_ready_evolution() -> Popple:
	for p in party.members:
		if p.evolve_target(db) != null:
			return p
	for p in party.members:
		if p.meet_next_stage(db):
			print("[popple] test: %s ready to evolve" % p.species.id)
			return p
	return null


# ---------- v0.5 Harvest Market (HarvestRules, data/harvest.json) ----------
## Popples on an expedition leave the party (so they never follow, fight or get picked) and come back on collect.
## The save's "harvest" block holds the Harvest list (box), the expeditions and the storehouse; a v6-and-older
## save stored only the Harvest list there (an Array), which loads as the box with no expeditions or goods.

const HARVEST_REGION := "hunto"  ## the region whose sites and market you use (the only playable one)
var harvest_state := HarvestRules.State.new()


func harvest_unlocked() -> bool:
	return HarvestRules.is_unlocked(HARVEST_REGION, dojos_beaten, flags)


## Debug / testing: force Harvest and the Market open (F6 in the field toggles it).
func harvest_force_unlock(on: bool = true) -> void:
	var i := flags.find(HarvestRules.DEBUG_FLAG)
	if on and i < 0:
		flags.append(HarvestRules.DEBUG_FLAG)
	elif not on and i >= 0:
		flags.remove_at(i)


func harvest_slots() -> int:
	return PoppleAffinity.harvest_slots(race_data())


## Popples that can be sent: party and Harvest list, minus mounts and fliers.
func harvest_candidates() -> Array[Popple]:
	var out: Array[Popple] = []
	for p in party.members + party.harvest:
		if HarvestRules.can_work(p.species):
			out.append(p)
	return out


## Sends Popples (by uid) to a site. Returns "" or the reason it was refused.
func harvest_dispatch(site_id: String, uids: Array) -> String:
	var picked: Array = []
	for u in uids:
		var p := party.get_uid(int(u))
		if p != null and not picked.has(p):
			picked.append(p)
	var left := 0
	for p in party.members:
		if not picked.has(p):
			left += 1
	var err := HarvestRules.dispatch_error(harvest_state, site_id, picked, harvest_slots(), left)
	if err != "":
		return err
	for p in picked:
		party.members.erase(p)
		party.harvest.erase(p)
	harvest_state.dispatch(site_id, picked, play_time, rng.randi(), knowledge.value)
	print("[popple] harvest dispatch %s x%d (%.0f s)" % [site_id, picked.size(), harvest_state.remaining(harvest_state.expeditions.size() - 1, play_time)])
	return ""


## Brings a finished crew home (back into the party, or the Harvest list when the party is full).
func harvest_collect(i: int) -> Dictionary:
	var r := harvest_state.collect(i, play_time)
	if r.is_empty():
		return r
	for p in r["workers"]:
		party.add(p)
	print("[popple] harvest collect %s %s" % [r["site"], r["goods"]])
	return r


## Every finished crew. Returns the number collected.
func harvest_collect_all() -> int:
	var n := 0
	var i := harvest_state.expeditions.size() - 1
	while i >= 0:
		if not harvest_collect(i).is_empty():
			n += 1
		i -= 1
	return n


func harvest_ready_count() -> int:
	var n := 0
	for i in harvest_state.expeditions.size():
		if harvest_state.is_done(i, play_time):
			n += 1
	return n


## Sells at the Harvest Market stall. Returns petals earned.
func harvest_sell(good_id: String, rarity: int, n: int = 1) -> int:
	var pet := harvest_state.sell(good_id, rarity, n, HARVEST_REGION)
	bag.petals += pet
	return pet


func harvest_to_save() -> Dictionary:
	var d := harvest_state.to_dict()
	d["box"] = party.harvest.map(func(p: Popple) -> Dictionary: return p.to_dict())
	return d


func harvest_from_save(v: Variant) -> void:
	var box: Array = v if v is Array else (v.get("box", []) if v is Dictionary else [])
	for pd in box:
		var p := Popple.from_dict(pd, db)
		if p:
			party.harvest.append(p)
	harvest_state = HarvestRules.State.from_dict(v, db) if v is Dictionary else HarvestRules.State.new()


## A toast once per crew when it gets back (the Scroll's Harvest tab collects it).
func _harvest_notify() -> void:
	for i in harvest_state.expeditions.size():
		var e: Dictionary = harvest_state.expeditions[i]
		if not e.get("told", false) and harvest_state.is_done(i, play_time):
			e["told"] = true
			Events.toast.emit("Your crew is back from %s. Scroll > Harvest" % String(HarvestRules.site(String(e["site"])).get("name", "")))


## Debug keys: F6 toggles the Harvest force-unlock, F7 finishes every expedition now.
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_F6:
		harvest_force_unlock(not flags.has(HarvestRules.DEBUG_FLAG))
		Events.toast.emit("Harvest: debug unlock %s" % ("on" if flags.has(HarvestRules.DEBUG_FLAG) else "off"))
	elif k.physical_keycode == KEY_F7 and not harvest_state.expeditions.is_empty():
		harvest_state.rush(play_time)
		Events.toast.emit("Harvest: crews are back (debug)")


# ---------- class output, Resonance ----------

## Resonance per event (proposal, docs/V03-NUMBERS.md).
const RES := {"popple_hit": 1.0, "hero_hit": 0.5, "calm": 6.0, "battle_ko": 6.0, "harvest_tick": 1.0, "harvest_every": 20.0}
## Gear drops: chance per calmed wild Popple; rarity weights Common..Mythical.
const GEAR_DROP_CHANCE := 0.15
const GEAR_RARITY_WEIGHTS := [600, 250, 100, 40, 9, 1]


## Hero output (ClassRules): race x class affinity, plus the Hunfolk catch-up from Resonance stage and bond.
func hero_output() -> float:
	return ClassRules.output(race_data(), hero_class, gear.active_stage() if gear else 0, ClassRules.avg_bond(party.members))


func skill_mult(sd: SkillData) -> float:
	return hero_output() * (gear.skill_power_mult(sd.element) if gear else 1.0) * skill_progress.power_mult(sd.id) * skill_buff * combo_mult


## v0.4: the skill's field cooldown after its evolution stage.
func skill_cooldown(sd: SkillData) -> float:
	return sd.cooldown * skill_progress.cooldown_mult(sd.id)


## Skills the hero knows now (class skills + those learned by level), in board order.
func learned_skills() -> Array[StringName]:
	return SkillProgress.learned(hero_class, hero_level)


func in_battle() -> bool:
	return current_scene == BATTLE_SCENE


## A skill was used (field or battle): count it toward its next stage; toast when it becomes ready.
func on_skill_used(sd: SkillData) -> void:
	if sd == null:
		return
	if skill_progress.add_use(sd.id, hero_level):
		Events.skill_ready.emit(sd.id)
		Events.toast.emit("%s can evolve! Scroll > Skills" % sd.display_name)


func evolve_skill(id: StringName) -> bool:
	if not skill_progress.evolve(id, hero_level):
		return false
	var sd := SkillDB.get_skill(id)
	Events.skill_evolved.emit(id, skill_progress.get_stage(id))
	print("[popple] skill evolved %s %s" % [id, SkillProgress.roman(skill_progress.get_stage(id))])
	if sd:
		Events.toast.emit("%s evolved to stage %s" % [sd.display_name, SkillProgress.roman(skill_progress.get_stage(id))])
	return true


## Equip a learned skill into a slot of a loadout (default: the active one). Out of combat only.
func equip_skill(slot: int, id: StringName, set_i: int = -1) -> bool:
	if in_battle() or not learned_skills().has(id):
		return false
	loadouts.equip(loadouts.active if set_i < 0 else set_i, slot, id)
	Events.loadout_changed.emit()
	return true


func select_loadout(i: int) -> bool:
	if not loadouts.select(i, in_battle()):
		return false
	Events.loadout_changed.emit()
	print("[popple] loadout %d" % (i + 1))
	return true


## Field / battle versions of a skill's move with the output multiplier baked into its power.
func skill_move(sd: SkillData, battle := false) -> MoveData:
	var m := sd.battle_move() if battle else sd.to_move()
	m.power = int(round(m.power * skill_mult(sd)))
	return m


func attack_move() -> MoveData:
	var cd := class_data()
	var m: MoveData = (cd.attack_move.duplicate() if cd and cd.attack_move else HeroClass.move(HeroClass.for_hero(hero), "attack"))
	m.power = int(round(m.power * hero_output()))
	return m


func first_contract_element() -> int:
	if contracted.is_empty():
		return -1
	var sp := db.get_species(StringName(contracted[0]))
	return PoppleAffinity.primary_element(sp) if sp else -1


## Adds Resonance to the equipped set (race fast elements x1.25). Emits a stage-up when a stage is reached.
func add_resonance(el: int, base: float, why: String = "") -> void:
	if gear == null or el == Elements.Type.NEUTRAL or el < 0:
		return
	var rate := PoppleAffinity.resonance_rate(race_data(), el, first_contract_element())
	var up := gear.add(el, base, rate)
	Events.resonance_gained.emit(el, gear.amount(el))
	print("[popple] resonance %s +%.1f (%s) = %.1f" % [Elements.name_of(el), base * rate, why, gear.amount(el)])
	if up > 0:
		print("[popple] resonance stage %s %d" % [Elements.name_of(el), up])
		Events.resonance_stage_up.emit(el, up)


func on_popple_hit(p: Popple) -> void:
	if p == null:
		return
	add_resonance(PoppleAffinity.primary_element(p.species), RES["popple_hit"], "hit")
	p.add_bond(PoppleAffinity.bond_gain(race_data(), p, Contract.BOND["hit_gain"] * 0.25, gear))


## A hero hit while Popples are out: half a point to the lead Popple's element.
func on_hero_hit() -> void:
	var lead := party.lead()
	if lead:
		add_resonance(PoppleAffinity.primary_element(lead.species), RES["hero_hit"], "hero hit")


## A wild Popple calmed (the field "kill"): every Popple out with you resonates; maybe a gear drop.
func on_calm() -> void:
	for p in party.team:
		add_resonance(PoppleAffinity.primary_element(p.species), RES["calm"], "calm")
	if not flags.has("first_gear") or rng.randf() < GEAR_DROP_CHANCE:
		flags.append("first_gear")  # the first calm always drops a set, so feeding can be found early
		drop_gear()


## Only the starter sets drop for now: your class's set, with a rolled rarity.
func drop_gear() -> GearSet:
	var total := 0
	for w in GEAR_RARITY_WEIGHTS:
		total += w
	var roll := rng.randi_range(1, total)
	var r := 0
	for i in GEAR_RARITY_WEIGHTS.size():
		roll -= GEAR_RARITY_WEIGHTS[i]
		if roll <= 0:
			r = i
			break
	var g := GearSet.starter(class_data(), r)
	gear_bag.append(g)
	Events.toast.emit("Found gear: %s %s" % [g.rarity_name(), g.display_name])
	return g


## Switch to a carried set, feeding the equipped one into it (races-classes.md 7b). Returns {element: gained}.
func switch_gear(i: int) -> Dictionary:
	if i < 0 or i >= gear_bag.size():
		return {}
	var nw: GearSet = gear_bag[i]
	var gained := nw.feed_from(gear)
	gear_bag.remove_at(i)
	gear = nw
	Events.gear_changed.emit()
	return gained


func knowledge_mult(watching := true) -> float:
	return PoppleAffinity.knowledge_mult(race_data(), hero_class, watching)


## The Suiren slice is always at dusk: it counts as night for Yomayu.
func is_night() -> bool:
	return true


func compat_mult(sp: PoppleSpecies) -> float:
	return PoppleAffinity.compat_mult(race_data(), sp, gear, is_night(), flags.has("harvest_suiren"))


## Popple attack multiplier in the field: Banner Shout / Rally Cry, Rain Dance.
func popple_attack_mult(p: Popple) -> float:
	var m := pet_buff * tamer.mult()
	if weather == "rain" and p != null:
		var el := PoppleAffinity.primary_element(p.species)
		if el == Elements.Type.WATER:
			m *= 1.2
		elif el == Elements.Type.FIRE:
			m *= 0.8
	return m


func hero_name() -> String:
	return String(HERO_NAMES.get(hero, hero.capitalize()))


func other_hero() -> String:
	return "girl" if hero == "boy" else "boy"


func hero_stats() -> Stats:
	return ClassRules.hero_stats(race_data(), class_data(), hero_level)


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
	var ready_before := skill_progress.ready_list(learned_skills(), from)
	var r := CombatTuning.add_hero_xp(hero_level, hero_xp, amount)
	hero_level = r["level"]
	hero_xp = r["xp"]
	if r["gained"] > 0:
		hero_hp = -1
		var unlocks: Array = []
		for id in SkillProgress.newly_learned(hero_class, from, hero_level):
			var sd := SkillDB.get_skill(id)
			unlocks.append(sd.display_name if sd else String(id))
		var evo: Array = []
		for id in skill_progress.ready_list(learned_skills(), hero_level):
			if not ready_before.has(id):
				var sd2 := SkillDB.get_skill(id)
				evo.append(sd2.display_name if sd2 else String(id))
		var miles: Array = CombatTuning.milestones_between(from, hero_level).map(func(m: Dictionary) -> String: return String(m["name"]))
		pending_levelups.append({"name": hero_name(), "from": from, "to": hero_level,
			"gains": _hero_gains(from, hero_level), "hero": true, "unlocks": unlocks, "evo_ready": evo, "milestones": miles})
	return r["gained"]


func hero_xp_to_next() -> int:
	return CombatTuning.hero_xp_to_next(hero_level)


func _hero_gains(a: int, b: int) -> Dictionary:
	var x := ClassRules.hero_stats(race_data(), class_data(), a)
	var y := ClassRules.hero_stats(race_data(), class_data(), b)
	return {"HP": y.hp - x.hp, "POW": y.pwr - x.pwr, "GRD": y.grd - x.grd, "SPR": y.spr - x.spr, "SPD": y.spd - x.spd}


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
	var rd := race_data()
	for p in party.members:
		p.bond = PoppleAffinity.tick_bond(rd, p, out.has(p), dt, gear)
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
	get_tree().change_scene_to_file(_v06_scene_for(path))  # v0.6 environment: WORLD_SCENE -> the current area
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


const GATE_COOLDOWN := 4.0  ## seconds after "Not yet" before the dojo gate can trigger again
var gate_cooldown := 0.0
var left_dojo := false


## Dojo entrance "Not yet": back outside the gate without a battle.
func leave_dojo() -> void:
	returning_from_battle = true
	left_dojo = true
	gate_cooldown = GATE_COOLDOWN
	print("[popple] left the dojo")
	goto_scene(WORLD_SCENE)


## v0.5 Pale Keep: queue the next unseen dream visit for this trigger (save / sleep / dojo / boss).
## Returns true when a visit is queued. The world opens it on its next _ready (or right away via enter_dream()).
func request_dream(trigger: String) -> bool:
	if dream_pending != "":
		return true
	dream_pending = DreamKeep.next_visit(trigger, dream_seen, dojos_beaten)
	return dream_pending != ""


func enter_dream() -> void:
	if dream_pending != "":
		goto_scene(DREAM_SCENE, false)


## Called by the Pale Keep when a visit ends: mark it seen and wake up in the world (which autosaves).
func finish_dream() -> void:
	if dream_pending != "" and not dream_seen.has(dream_pending):
		dream_seen.append(dream_pending)
	dream_pending = ""
	goto_scene(WORLD_SCENE)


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
	var eq: Array = []
	for e in equipped:
		eq.append(String(e))
	return _v06_save_keys({"loadouts": loadouts.to_dict(), "skill_progress": skill_progress.to_dict(), "mounts": mounts_to_save(),
		"version": SAVE_VERSION, "saved_at": Time.get_datetime_string_from_system(),
		"scene": current_scene if current_scene != "" else WORLD_SCENE,
		"pos": [world_pos.x, world_pos.y], "has_pos": has_world_pos,
		"hero": hero, "race": race, "class": hero_class, "path": path_id(), "gear": gear.to_dict() if gear else {},
		"gear_bag": gear_bag.map(func(g: GearSet) -> Dictionary: return g.to_dict()), "hero_level": hero_level, "hero_xp": hero_xp, "hero_hp": hero_hp,
		"party": members, "harvest": harvest_to_save(), "bag": bag.to_dict(), "flags": Array(flags),
		"equipped": eq, "knowledge": knowledge.value.duplicate(),
		"explored": Marshalls.raw_to_base64(exploration.visited) if not exploration.visited.is_empty() else "", "essence": essence,
		"dojos": Array(dojos_beaten), "dream_seen": Array(dream_seen), "contracted": Array(contracted), "seen": Array(seen_species),
		"calmed": calmed, "play_time": play_time, "region_time": region_time,
	})


func from_dict(d: Dictionary) -> void:
	hero = String(d.get("hero", "boy"))
	# v2 saves have no race or class: Hunfolk with the hero's v0.2 class (boy Swordsman, girl Wizard)
	race = String(d.get("race", "hunfolk"))
	hero_class = String(d.get("class", HeroClass.for_hero(hero)))
	# v0.4b migration: v0.3 / v0.4a classes still exist (they are branch classes now) and keep their skills,
	# loadouts and evolution; the save only gains the path the class sits under (derived on load, written on save).
	if RaceClassDB.cls(hero_class) == null:
		hero_class = HeroClass.for_hero(hero)
	reset_run()
	if d.get("gear") is Dictionary and not (d["gear"] as Dictionary).is_empty():
		gear = GearSet.from_dict(d["gear"])
	for gd in d.get("gear_bag", []):
		if gd is Dictionary:
			gear_bag.append(GearSet.from_dict(gd))
	hero_level = int(d.get("hero_level", 5))
	hero_xp = int(d.get("hero_xp", 0))
	hero_hp = int(d.get("hero_hp", -1))
	party = Party.new()
	for pd in d.get("party", []):
		var p := Popple.from_dict(pd, db)
		if p:
			party.members.append(p)
	harvest_from_save(d.get("harvest", []))
	bag = Bag.from_dict(d.get("bag", {}))
	flags = PackedStringArray(d.get("flags", []))
	skill_progress = SkillProgress.from_dict(d.get("skill_progress", {}))
	if d.get("loadouts") is Dictionary:
		loadouts = Loadouts.from_dict(d["loadouts"], learned_skills())
	else:
		# v2 / v3 saves: one "equipped" list (v2 holds v0.2 ids, which fall back to the class's Q / E / F)
		var eq: Array[StringName] = []
		for e in d.get("equipped", []):
			if learned_skills().has(StringName(e)) and not eq.has(StringName(e)):
				eq.append(StringName(e))
		loadouts = Loadouts.make(eq if eq.size() == 3 else default_loadout())
	mounts_from_save(d.get("mounts", {}))
	knowledge = Contract.Knowledge.new()
	var kv: Dictionary = d.get("knowledge", {})
	for k in kv:
		knowledge.value[String(k)] = int(kv[k])
	exploration = Contract.Exploration.new()
	exploration.visited = Marshalls.base64_to_raw(String(d.get("explored", "")))
	essence = float(d.get("essence", Contract.ESSENCE["start"]))
	dojos_beaten = PackedStringArray(d.get("dojos", []))
	dream_seen = PackedStringArray(d.get("dream_seen", []))  # v5 and older: no visits seen yet
	contracted = PackedStringArray(d.get("contracted", []))
	seen_species = PackedStringArray(d.get("seen", ["foxkit", "froggle"]))
	calmed = int(d.get("calmed", 0))
	play_time = float(d.get("play_time", 0.0))
	region_time = float(d.get("region_time", 0.0))
	var pos: Array = d.get("pos", [0, 0])
	world_pos = Vector2(float(pos[0]), float(pos[1]))
	has_world_pos = bool(d.get("has_pos", false))
	current_scene = WORLD_SCENE
	_v06_load_keys(d)  # v0.6 environment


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
	print("[popple] loaded save: %s %s %s Lv %d, %d Popples, save v%d" % [hero, race, hero_class, hero_level, party.members.size(), int(d.get("version", 1))])
	goto_scene(WORLD_SCENE, false)
	return true


# ---------- platform helpers ----------

## True when the touch UI should show (see Layout: touch seen, a mobile device or browser, or ?touch=1;
## a physical key press hides it again on desktop).
func wants_touch() -> bool:
	return Layout.touch_ui


## URL query helper for web smoke tests (e.g. ?hero=girl&scene=battle).
func url_param(name: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('%s') || ''" % name, true)
	return String(v) if v != null else ""


# --- v0.6 environment: areas (Hunto towns and roads), travel, per-area exploration ---
## Game.area is the area the world shows ("suiren" = the hand-built WORLD_SCENE). Saves gain three additive keys:
## area (missing = suiren), areas_seen, explored_areas (area id -> base64; "explored" stays Suiren's). No version bump.
const AREA_SCENE := "res://scenes/world/area.tscn"
var area := "suiren"
var areas_seen: PackedStringArray = PackedStringArray(["suiren"])
var explored_areas: Dictionary = {}  ## visited cells of every area except the current one (Game.exploration)
var travel_mount := ""  ## the mount carried through an exit (AreaRuntime mounts it on arrival)
var travel_air := false
var travel_from := ""


func _v06_reset() -> void:
	area = "suiren"
	areas_seen = PackedStringArray(["suiren"])
	explored_areas = {}
	travel_mount = ""
	travel_air = false
	travel_from = ""


## The scene that shows an area: Suiren (and any scene-backed area) its own scene, every other area area.tscn.
func area_scene(id: String) -> String:
	var db := WorldDB.shared()
	if id == "suiren" or not db.has_area(id):
		return WORLD_SCENE
	return db.scene_of(id) if db.is_scene_backed(id) else AREA_SCENE


func _v06_scene_for(path: String) -> String:
	return area_scene(area) if path == WORLD_SCENE else path


## Makes `id` the current area: the old area's visited cells go to explored_areas, the new one's come back.
func v06_enter_area(id: String) -> void:
	if id == "" or id == area:
		return
	explored_areas[area] = exploration.visited
	exploration = Contract.Exploration.new()
	exploration.visited = explored_areas.get(id, PackedByteArray())
	explored_areas.erase(id)
	area = id
	if not areas_seen.has(id):
		areas_seen.append(id)


## Display name of the current (or a given) area.
func area_name(id: String = "") -> String:
	var a := area if id == "" else id
	if a == "suiren":
		return "Suiren docks"
	var db := WorldDB.shared()
	return db.display_name(a) if db.has_area(a) else a.capitalize()


## Go to an area and arrive at an entry: an exit id (its spawn), "launch", "dock", a named point or "" (the area's
## spawn). Sets world_pos from data (Suiren's PlayerSpawn is never moved). Returns false for an unknown area.
func travel(area_id: String, entry_id: String = "") -> bool:
	var db := WorldDB.shared()
	if area_id != "suiren" and not db.has_area(area_id):
		push_warning("travel: no area %s" % area_id)
		return false
	v06_enter_area(area_id)
	var c := db.entry_cell(area_id, entry_id)
	if c.x >= 0.0:
		world_pos = AreaLayout.to_px([c.x, c.y])
		has_world_pos = true
	else:
		has_world_pos = false  # the scene's own PlayerSpawn (Suiren: the docks)
	returning_from_battle = false
	print("[popple] travel %s:%s" % [area_id, entry_id])
	goto_scene(WORLD_SCENE)
	return true


## Story hook (V06-INTEGRATION): alias of travel; Suiren's default spawn is the docks.
func goto_area(area_id: String, spawn_id: String = "") -> bool:
	if spawn_id == "" and area_id == "suiren":
		spawn_id = "docks"
	travel_mount = ""
	travel_from = area
	return travel(area_id, spawn_id)


func _v06_save_keys(d: Dictionary) -> Dictionary:
	var suiren_vis: PackedByteArray = exploration.visited if area == "suiren" else explored_areas.get("suiren", PackedByteArray())
	d["explored"] = Marshalls.raw_to_base64(suiren_vis) if not suiren_vis.is_empty() else ""
	d["area"] = area
	d["areas_seen"] = Array(areas_seen)
	var ex := {}
	for k in explored_areas:
		var v: PackedByteArray = explored_areas[k]
		if k != "suiren" and not v.is_empty():
			ex[k] = Marshalls.raw_to_base64(v)
	if area != "suiren" and not exploration.visited.is_empty():
		ex[area] = Marshalls.raw_to_base64(exploration.visited)
	d["explored_areas"] = ex
	return d


func _v06_load_keys(d: Dictionary) -> void:
	_v06_reset()
	var seen: Variant = d.get("areas_seen", ["suiren"])
	areas_seen = PackedStringArray(seen if seen is Array else ["suiren"])
	if not areas_seen.has("suiren"):
		areas_seen.insert(0, "suiren")
	var ex: Variant = d.get("explored_areas", {})
	if ex is Dictionary:
		for k in ex:
			explored_areas[String(k)] = Marshalls.base64_to_raw(String(ex[k]))
	var want := String(d.get("area", "suiren"))
	if want == "suiren" or want == "":
		return
	if WorldDB.shared().has_area(want):
		v06_enter_area(want)
	else:
		has_world_pos = false  # an area this build does not have: wake at the Suiren docks, not at its pos
# --- end v0.6 environment ---
