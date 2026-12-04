class_name ClassData
extends Resource
## A hero class (farm/races-classes section 6). Written by tools/import_races_classes.gd. Pure data.

@export var id: StringName = &""
@export var display_name: String = ""
@export var house: String = ""
@export_enum("base", "advanced") var tier: String = "base"
@export var unlock: String = ""
@export_multiline var field_text: String = ""
@export_multiline var grid_text: String = ""
@export var equipment: String = ""
@export var popples_harvest: String = ""
@export var popples_fight: String = ""
@export var from_classes: PackedStringArray = PackedStringArray()
## Race id -> "strong" | "normal" (mirror of RaceData.class_affinities).
@export var races: Dictionary = {}
## The class's Q / E / F skills (SkillData ids in data/skills/), in slot order.
@export var skill_ids: Array[StringName] = []

@export_group("Numbers")
## stats = [hp, pow, grd, spr, spd] like HeroClass.CLASSES
@export var base_stats: Stats
## Stats that the strong-affinity growth bonus applies to (Stats field names: hp, pwr, grd, spr, spd).
@export var main_stats: PackedStringArray = PackedStringArray()
@export var attack_move: MoveData
@export_enum("slash", "orb") var attack_style: String = "slash"
@export_enum("Neutral", "Water", "Fire", "Plant", "Earth", "Wind", "Lightning", "Frost", "Light", "Shadow") var element: int = Elements.Type.NEUTRAL
@export var grid_move: int = 4
@export var grid_jump: int = 2
@export var color: Color = Color("ffd27a")

@export_group("Resonance Gear")
@export var starter_set_name: String = ""
@export var starter_pieces: PackedStringArray = PackedStringArray()
@export var starter_race_variants: Dictionary = {}  ## race id -> how that race wears the set
## Element name (lowercase) -> [stage1, stage2, stage3] look notes from the doc's attunement path.
@export var attunement: Dictionary = {}
@export var looks: Dictionary = {}  ## race id -> look note


func strong_for(race_id: String) -> bool:
	return String(races.get(race_id, "")) == "strong"
@export_group("v0.4a tiers (data hooks, empty until designed)")
## Skills unlocked by the Awakening milestone (hero level 60) and Succession (65): CombatTuning.tier_skills().
@export var awakening_skills: Array[StringName] = []
@export var succession_skills: Array[StringName] = []
